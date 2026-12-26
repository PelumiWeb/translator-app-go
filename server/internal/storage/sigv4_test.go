package storage

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"
)

// AWS's own worked examples, from the S3 documentation ("Signature
// Calculations for the Authorization Header" and "Authenticating Requests:
// Using Query Parameters").
var (
	exampleCredentials = Credentials{AccessKeyID: "AKIAIOSFODNN7EXAMPLE", SecretAccessKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"}
	exampleTime        = time.Date(2013, 5, 24, 0, 0, 0, 0, time.UTC)
)

func TestSignMatchesAWSsExamples(t *testing.T) {
	tests := []struct {
		name, method, url, body string
		header                  map[string]string
		want                    string
	}{
		{"GET object", "GET", "https://examplebucket.s3.amazonaws.com/test.txt", "",
			map[string]string{"Range": "bytes=0-9"},
			"f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41"},
		{"PUT object", "PUT", "https://examplebucket.s3.amazonaws.com/test%24file.text", "Welcome to Amazon S3.",
			map[string]string{"Date": "Fri, 24 May 2013 00:00:00 GMT", "X-Amz-Storage-Class": "REDUCED_REDUNDANCY"},
			"98ad721746da40c64f1a55b78f14c238d841ea1380cd77a1b5971af0ece108bd"},
		{"GET bucket, with a query", "GET", "https://examplebucket.s3.amazonaws.com/?max-keys=2&prefix=J", "", nil,
			"34b48302e7b5fa45bde8084f4b7868a86f0a534bc59db6670ed5711ef69dc6f7"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			req, err := http.NewRequest(tt.method, tt.url, nil)
			if err != nil {
				t.Fatal(err)
			}
			for name, value := range tt.header {
				req.Header.Set(name, value)
			}
			exampleCredentials.sign(req, []byte(tt.body), "us-east-1", exampleTime)
			if got := req.Header.Get("Authorization"); !strings.HasSuffix(got, "Signature="+tt.want) {
				t.Errorf("Authorization = %s\nwant signature %s", got, tt.want)
			}
		})
	}
}

func TestPresignMatchesAWSsExample(t *testing.T) {
	u, err := url.Parse("https://examplebucket.s3.amazonaws.com/test.txt")
	if err != nil {
		t.Fatal(err)
	}
	exampleCredentials.presign("GET", u, "us-east-1", exampleTime, 24*time.Hour)
	if got, want := u.Query().Get("X-Amz-Signature"), "aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404"; got != want {
		t.Errorf("signature = %s, want %s", got, want)
	}
}
