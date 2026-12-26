package storage

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"time"
)

// Credentials sign requests to an S3 API with AWS Signature Version 4, the
// two ways it is used here: a request signed in its headers, and a link
// signed in its query. The SDK does the same and much more, for about twenty
// modules.
type Credentials struct {
	AccessKeyID     string
	SecretAccessKey string
}

const (
	algorithm       = "AWS4-HMAC-SHA256"
	unsignedPayload = "UNSIGNED-PAYLOAD"
	amzTime         = "20060102T150405Z"
)

// sign adds the headers that sign req, whose body is body. Every header
// already on req is covered, and so must not change afterwards.
func (c Credentials) sign(req *http.Request, body []byte, region string, now time.Time) {
	now = now.UTC()
	payload := hexSHA256(body)
	req.Header.Set("X-Amz-Date", now.Format(amzTime))
	req.Header.Set("X-Amz-Content-Sha256", payload)

	headers := map[string]string{"host": req.URL.Host}
	for name, values := range req.Header {
		headers[strings.ToLower(name)] = strings.TrimSpace(strings.Join(values, ","))
	}
	names := make([]string, 0, len(headers))
	for name := range headers {
		names = append(names, name)
	}
	slices.Sort(names)
	var canonical strings.Builder
	for _, name := range names {
		canonical.WriteString(name + ":" + headers[name] + "\n")
	}
	signed := strings.Join(names, ";")

	signature := c.signature(req.Method, req.URL, canonical.String(), signed, payload, region, now)
	req.Header.Set("Authorization", algorithm+
		" Credential="+c.AccessKeyID+"/"+scope(region, now)+
		",SignedHeaders="+signed+",Signature="+signature)
}

// presign adds to u the query that lets anyone who has it make one kind of
// request, until ttl has passed.
func (c Credentials) presign(method string, u *url.URL, region string, now time.Time, ttl time.Duration) {
	now = now.UTC()
	query := u.Query()
	query.Set("X-Amz-Algorithm", algorithm)
	query.Set("X-Amz-Credential", c.AccessKeyID+"/"+scope(region, now))
	query.Set("X-Amz-Date", now.Format(amzTime))
	query.Set("X-Amz-Expires", strconv.Itoa(int(ttl.Seconds())))
	query.Set("X-Amz-SignedHeaders", "host")
	u.RawQuery = canonicalQuery(query)
	signature := c.signature(method, u, "host:"+u.Host+"\n", "host", unsignedPayload, region, now)
	u.RawQuery += "&X-Amz-Signature=" + signature
}

func (c Credentials) signature(method string, u *url.URL, headers, signed, payload, region string, now time.Time) string {
	request := strings.Join([]string{
		method, u.EscapedPath(), canonicalQuery(u.Query()), headers, signed, payload,
	}, "\n")
	toSign := strings.Join([]string{
		algorithm, now.Format(amzTime), scope(region, now), hexSHA256([]byte(request)),
	}, "\n")

	key := hmacSHA256([]byte("AWS4"+c.SecretAccessKey), now.Format("20060102"))
	for _, part := range []string{region, "s3", "aws4_request"} {
		key = hmacSHA256(key, part)
	}
	return hex.EncodeToString(hmacSHA256(key, toSign))
}

func scope(region string, now time.Time) string {
	return now.Format("20060102") + "/" + region + "/s3/aws4_request"
}

// canonicalQuery is the query sorted by name and escaped as AWS wants it: a
// space as %20, where Encode writes "+".
func canonicalQuery(q url.Values) string {
	return strings.ReplaceAll(q.Encode(), "+", "%20")
}

func hexSHA256(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

func hmacSHA256(key []byte, data string) []byte {
	h := hmac.New(sha256.New, key)
	h.Write([]byte(data))
	return h.Sum(nil)
}
