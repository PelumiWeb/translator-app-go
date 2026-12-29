package main

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/PelumiWeb/translator-app-go/server/internal/config"
)

func TestR2IsAllOrNothing(t *testing.T) {
	cfg := config.Config{VoicesDir: t.TempDir(), MessagesDir: t.TempDir(), ReportsDir: t.TempDir(), LinksDir: t.TempDir()}
	kept, err := openKeptAudio(cfg)
	if err != nil || kept.inR2 {
		t.Fatalf("with none set: inR2 = %v, %v; want the disk", kept.inR2, err)
	}
	kept.Close()
	cfg.R2Bucket = "shinar"
	if _, err := openKeptAudio(cfg); err == nil {
		t.Error("a bucket without its keys was accepted")
	}
}

func TestCopyToR2(t *testing.T) {
	objects := map[string]string{}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPut {
			body, _ := io.ReadAll(r.Body)
			objects[r.URL.Path] = string(body)
			return
		}
		object, ok := objects[r.URL.Path]
		if !ok {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		_, _ = io.WriteString(w, object)
	}))
	defer server.Close()

	kept, err := openKeptAudio(config.Config{
		VoicesDir: t.TempDir(), MessagesDir: t.TempDir(), ReportsDir: t.TempDir(), LinksDir: t.TempDir(),
		R2AccountID: "account", R2Bucket: "shinar", R2AccessKeyID: "id", R2SecretAccessKey: "secret",
	})
	if err != nil {
		t.Fatal(err)
	}
	defer kept.Close()
	for i := range kept.folders {
		kept.folders[i].r2.Endpoint = server.URL
	}
	for i, key := range []string{"ada.wav", "note.wav"} {
		if err := kept.folders[i].local.Put(t.Context(), key, strings.NewReader("sound of "+key)); err != nil {
			t.Fatal(err)
		}
	}
	objects["/shinar/messages/note.wav"] = "cut sh" // an earlier copy that was interrupted

	for _, want := range []string{
		"voices    1 copied, 0 already there\nmessages  1 copied, 0 already there\nreports   0 copied, 0 already there\nlinks     0 copied, 0 already there\n",
		"voices    0 copied, 1 already there\nmessages  0 copied, 1 already there\nreports   0 copied, 0 already there\nlinks     0 copied, 0 already there\n",
	} {
		var out strings.Builder
		if err := kept.copyToR2(t.Context(), &out); err != nil {
			t.Fatal(err)
		}
		if out.String() != want {
			t.Errorf("said:\n%swant:\n%s", &out, want)
		}
	}
	if objects["/shinar/voices/ada.wav"] != "sound of ada.wav" || objects["/shinar/messages/note.wav"] != "sound of note.wav" {
		t.Errorf("in the bucket: %v", objects)
	}
	if _, err := kept.folders[0].local.Open(t.Context(), "ada.wav"); err != nil {
		t.Errorf("the original is gone: %v", err)
	}
}
