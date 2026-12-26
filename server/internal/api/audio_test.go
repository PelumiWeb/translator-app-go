package api

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// linkedAudio is a store phones download from directly.
type linkedAudio struct {
	fakeAudio
	err error
}

func (a *linkedAudio) Link(key string, ttl time.Duration) (string, error) {
	return "https://bucket.example/" + key + "?for=" + ttl.String(), a.err
}

func TestServeAudio(t *testing.T) {
	request := func(store AudioStore, key string) (*httptest.ResponseRecorder, error) {
		w := httptest.NewRecorder()
		return w, serveAudio(w, httptest.NewRequest("GET", "/audio", nil), store, key, "message.wav")
	}

	kept := &fakeAudio{}
	if err := kept.Put(t.Context(), "k.wav", strings.NewReader("sound")); err != nil {
		t.Fatal(err)
	}
	w, err := request(kept, "k.wav")
	if err != nil || w.Code != http.StatusOK || w.Body.String() != "sound" || w.Header().Get("Content-Type") != "audio/wav" {
		t.Errorf("from the server: %d %q, %v", w.Code, w.Body, err)
	}

	w, err = request(&linkedAudio{}, "k.wav")
	if err != nil || w.Code != http.StatusFound || w.Header().Get("Location") != "https://bucket.example/k.wav?for=5m0s" {
		t.Errorf("by a link: %d to %q, %v", w.Code, w.Header().Get("Location"), err)
	}
	if got := w.Header().Get("Cache-Control"); got != "private, no-store" {
		t.Errorf("Cache-Control = %q: a cache could keep the link", got)
	}

	// On an error nothing is answered, so the caller can say what went wrong.
	for name, store := range map[string]AudioStore{"missing": kept, "no link": &linkedAudio{err: errors.New("bad key")}} {
		if w, err := request(store, "gone.wav"); err == nil || w.Body.Len() != 0 || len(w.Header()) != 0 {
			t.Errorf("%s: err = %v, answered %v %q", name, err, w.Header(), w.Body)
		}
	}
}
