package storage

import (
	"errors"
	"io"
	"io/fs"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"
)

// fakeBucket keeps objects in memory and answers as S3 does.
func fakeBucket(t *testing.T) (R2, map[string]string) {
	t.Helper()
	var mu sync.Mutex
	objects := map[string]string{}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		if !strings.HasPrefix(r.Header.Get("Authorization"), algorithm+" Credential=id/") {
			http.Error(w, "AccessDenied", http.StatusForbidden)
			return
		}
		object, found := objects[r.URL.Path]
		switch r.Method {
		case http.MethodPut:
			body, _ := io.ReadAll(r.Body)
			objects[r.URL.Path] = string(body)
			return
		case http.MethodDelete:
			delete(objects, r.URL.Path)
			w.WriteHeader(http.StatusNoContent)
			return
		}
		if !found {
			http.Error(w, "NoSuchKey", http.StatusNotFound)
			return
		}
		http.ServeContent(w, r, "", time.Time{}, strings.NewReader(object))
	}))
	t.Cleanup(server.Close)
	return R2{Endpoint: server.URL, Bucket: "shinar", Prefix: "voices/", Credentials: Credentials{"id", "secret"}}, objects
}

func TestR2PutOpenDelete(t *testing.T) {
	store, objects := fakeBucket(t)
	checkR2(t, store)
	if len(objects) != 0 {
		t.Errorf("left in the bucket: %v", objects)
	}
}

// checkR2 stores a blob, reads it back and deletes it.
func checkR2(t *testing.T, store R2) {
	t.Helper()
	ctx := t.Context()
	const key, words = "check.wav", "audio bytes"
	if err := store.Put(ctx, key, strings.NewReader(words)); err != nil {
		t.Fatal(err)
	}
	if size, err := store.Size(ctx, key); err != nil || size != int64(len(words)) {
		t.Errorf("Size = %d, %v; want %d", size, err, len(words))
	}
	f, err := store.Open(ctx, key)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	if _, err := f.Seek(6, io.SeekStart); err != nil {
		t.Fatal(err)
	}
	if rest, err := io.ReadAll(f); err != nil || string(rest) != "bytes" {
		t.Errorf("after seeking, read %q, %v", rest, err)
	}

	for range 2 { // deleting what is gone is not an error
		if err := store.Delete(ctx, key); err != nil {
			t.Errorf("Delete: %v", err)
		}
	}
	if _, err := store.Open(ctx, key); !errors.Is(err, fs.ErrNotExist) {
		t.Errorf("opening a deleted blob: %v, want fs.ErrNotExist", err)
	}
	if _, err := store.Size(ctx, key); !errors.Is(err, fs.ErrNotExist) {
		t.Errorf("sizing a deleted blob: %v, want fs.ErrNotExist", err)
	}
}

func TestR2RefusesOtherKeys(t *testing.T) {
	store, objects := fakeBucket(t)
	for _, key := range []string{"", "..", "../reports/k.wav", "a/b.wav", "k.wav?x=1", "k wav"} {
		if err := store.Put(t.Context(), key, strings.NewReader("x")); err == nil {
			t.Errorf("Put(%q) was accepted", key)
		}
		if _, err := store.Link(key, time.Minute); err == nil {
			t.Errorf("Link(%q) was accepted", key)
		}
	}
	if len(objects) != 0 {
		t.Errorf("stored %v", objects)
	}
}

func TestR2SaysWhyItRefused(t *testing.T) {
	store, _ := fakeBucket(t)
	store.Credentials.AccessKeyID = "wrong"
	_, err := store.Open(t.Context(), "k.wav")
	if err == nil || !strings.Contains(err.Error(), "403") || !strings.Contains(err.Error(), "AccessDenied") {
		t.Errorf("err = %v, want the status and the reason", err)
	}
}

// TestLiveR2 does the same against the real bucket, and downloads by a link
// as a phone does (make r2-check).
func TestLiveR2(t *testing.T) {
	account := os.Getenv("R2_ACCOUNT_ID")
	if account == "" {
		t.Skip("needs R2_ACCOUNT_ID and the three beside it")
	}
	store := R2{
		Endpoint: "https://" + account + ".r2.cloudflarestorage.com", Bucket: os.Getenv("R2_BUCKET"), Prefix: "check/",
		Credentials: Credentials{os.Getenv("R2_ACCESS_KEY_ID"), os.Getenv("R2_SECRET_ACCESS_KEY")},
	}
	checkR2(t, store)

	if err := store.Put(t.Context(), "link.wav", strings.NewReader("audio bytes")); err != nil {
		t.Fatal(err)
	}
	defer store.Delete(t.Context(), "link.wav")
	link, err := store.Link("link.wav", time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	resp, err := http.Get(link)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK || string(body) != "audio bytes" {
		t.Fatalf("the link answered %d: %s", resp.StatusCode, body)
	}
	if got := resp.Header.Get("Cache-Control"); got != "private, no-store" {
		t.Errorf("Cache-Control = %q", got)
	}
}
