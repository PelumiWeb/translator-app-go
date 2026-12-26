package storage

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"time"
)

// R2 stores blobs in a Cloudflare R2 bucket through its S3 API (ADR 0040).
type R2 struct {
	Endpoint    string // https://<account ID>.r2.cloudflarestorage.com
	Bucket      string
	Prefix      string // a folder in the bucket, with its slash: "voices/"
	Credentials Credentials

	// Client defaults to an HTTP client with a timeout; tests replace it.
	Client *http.Client
}

const (
	// R2 has no regions to choose between, and wants this in signatures.
	r2Region = "auto"
	// Far above any recording. It only stops a wrong object filling memory.
	maxBlobBytes = 32 << 20
)

// blobKey is what every key looks like: random text and an extension, chosen
// by the server. Anything else is refused, as Local refuses to leave its
// directory.
var blobKey = regexp.MustCompile(`^[A-Za-z0-9_-]+(\.[A-Za-z0-9]+)?$`)

var r2Client = &http.Client{Timeout: 30 * time.Second}

// Put writes r to a new blob named key, replacing any existing one.
func (s R2) Put(ctx context.Context, key string, r io.Reader) error {
	// Held in memory: the signature covers a hash of the whole body, and a
	// recording is about a megabyte.
	body, err := io.ReadAll(r)
	if err != nil {
		return fmt.Errorf("reading blob %s: %w", key, err)
	}
	resp, err := s.do(ctx, http.MethodPut, key, body)
	if err != nil {
		return fmt.Errorf("writing blob %s: %w", key, err)
	}
	return resp.Body.Close()
}

// Open returns the blob for reading. It is fetched whole, because callers
// need to seek in it.
func (s R2) Open(ctx context.Context, key string) (io.ReadSeekCloser, error) {
	resp, err := s.do(ctx, http.MethodGet, key, nil)
	if err != nil {
		return nil, fmt.Errorf("opening blob %s: %w", key, err)
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, maxBlobBytes+1))
	if err != nil {
		return nil, fmt.Errorf("reading blob %s: %w", key, err)
	}
	if len(body) > maxBlobBytes {
		return nil, fmt.Errorf("blob %s is larger than any recording", key)
	}
	return inMemory{bytes.NewReader(body)}, nil
}

type inMemory struct{ *bytes.Reader }

func (inMemory) Close() error { return nil }

// Delete removes a blob. Deleting one that does not exist is not an error.
func (s R2) Delete(ctx context.Context, key string) error {
	resp, err := s.do(ctx, http.MethodDelete, key, nil)
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("deleting blob %s: %w", key, err)
	}
	return resp.Body.Close()
}

// Size returns how many bytes a blob has, or an error wrapping
// fs.ErrNotExist.
func (s R2) Size(ctx context.Context, key string) (int64, error) {
	resp, err := s.do(ctx, http.MethodHead, key, nil)
	if err != nil {
		return 0, fmt.Errorf("finding blob %s: %w", key, err)
	}
	return resp.ContentLength, resp.Body.Close()
}

// Link returns an address the blob can be downloaded from, by anyone who has
// it, for as long as ttl.
func (s R2) Link(key string, ttl time.Duration) (string, error) {
	u, err := s.url(key)
	if err != nil {
		return "", err
	}
	s.Credentials.presign(http.MethodGet, u, r2Region, time.Now(), ttl)
	return u.String(), nil
}

func (s R2) url(key string) (*url.URL, error) {
	if !blobKey.MatchString(key) {
		return nil, fmt.Errorf("bad blob key %q", key)
	}
	return url.Parse(s.Endpoint + "/" + s.Bucket + "/" + s.Prefix + key)
}

// do sends a signed request and returns its answer when it succeeded. A blob
// that is not there gives an error wrapping fs.ErrNotExist, as a file would.
func (s R2) do(ctx context.Context, method, key string, body []byte) (*http.Response, error) {
	u, err := s.url(key)
	if err != nil {
		return nil, err
	}
	req, err := http.NewRequestWithContext(ctx, method, u.String(), bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	if method == http.MethodPut {
		// Kept with the blob, and sent with it when a phone downloads it.
		req.Header.Set("Content-Type", "audio/wav")
		req.Header.Set("Cache-Control", "private, no-store")
	}
	s.Credentials.sign(req, body, r2Region, time.Now())

	client := s.Client
	if client == nil {
		client = r2Client
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("calling R2: %w", err)
	}
	if resp.StatusCode/100 == 2 {
		return resp, nil
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNotFound {
		return nil, fmt.Errorf("R2 answered 404: %w", fs.ErrNotExist)
	}
	detail, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
	return nil, errors.New("R2 answered " + strconv.Itoa(resp.StatusCode) + ": " + string(bytes.TrimSpace(detail)))
}
