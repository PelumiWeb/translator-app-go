package api

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/links"
	"github.com/PelumiWeb/translator-app-go/server/internal/models"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
)

// Fakes shared by the tests in this package. None of these tests needs a
// database.

type fakePinger struct{ err error }

func (f fakePinger) Ping(context.Context) error { return f.err }

// fakeJobs is an in-memory JobStore.
type fakeJobs struct {
	status string        // returned by Status; empty means the job is unknown
	events []queue.Event // returned by Events, filtered by afterSeq

	enqueueErr error

	resultKey string // returned by ResultAudio
	resultErr error
	// onEvents, if set, runs inside Events. By then the handler has already
	// subscribed, which lets a test publish an event "during" the replay.
	onEvents func()

	mu       sync.Mutex
	enqueued []string        // "lang key" per job created
	keys     map[string]bool // idempotency keys seen

	synthesized []string // "lang | text | voice key" per synthesis job created, then " | voice text" if it has one
}

func (f *fakeJobs) EnqueueOnce(_ context.Context, sourceLang, audioKey, idempotencyKey string) (string, bool, error) {
	if f.enqueueErr != nil {
		return "", false, f.enqueueErr
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	if idempotencyKey != "" && f.keys[idempotencyKey] {
		return testJobID, false, nil
	}
	if f.keys == nil {
		f.keys = map[string]bool{}
	}
	f.keys[idempotencyKey] = true
	f.enqueued = append(f.enqueued, sourceLang+" "+audioKey)
	return testJobID, true, nil
}

// ShareableSpeech finds nothing: the tests of links use the real store.
func (f *fakeJobs) ShareableSpeech(context.Context, string, string) (queue.Speech, error) {
	return queue.Speech{}, queue.ErrJobNotFound
}

func (f *fakeJobs) EnqueueSynthesis(_ context.Context, req queue.Synthesis, idempotencyKey string) (string, bool, error) {
	if f.enqueueErr != nil {
		return "", false, f.enqueueErr
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	if idempotencyKey != "" && f.keys[idempotencyKey] {
		return testJobID, false, nil
	}
	if f.keys == nil {
		f.keys = map[string]bool{}
	}
	f.keys[idempotencyKey] = true
	job := req.TargetLang + " | " + req.Text + " | " + req.VoiceKey
	if req.VoiceText != "" {
		job += " | " + req.VoiceText
	}
	f.synthesized = append(f.synthesized, job)
	return testJobID, true, nil
}

func (f *fakeJobs) ResultAudio(context.Context, string) (string, error) {
	if f.resultErr != nil {
		return "", f.resultErr
	}
	return f.resultKey, nil
}

func (f *fakeJobs) Status(context.Context, string) (string, error) {
	if f.status == "" {
		return "", queue.ErrJobNotFound
	}
	return f.status, nil
}

func (f *fakeJobs) Events(_ context.Context, _ string, afterSeq int) ([]queue.Event, error) {
	if f.onEvents != nil {
		f.onEvents()
	}
	var out []queue.Event
	for _, e := range f.events {
		if e.Seq > afterSeq {
			out = append(out, e)
		}
	}
	return out, nil
}

// fakeAudio is an in-memory AudioStore.
type fakeAudio struct {
	mu      sync.Mutex
	blobs   map[string]string
	deleted []string
}

func (a *fakeAudio) Put(ctx context.Context, key string, r io.Reader) error {
	data, err := io.ReadAll(r)
	if err != nil {
		return err
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.blobs == nil {
		a.blobs = map[string]string{}
	}
	a.blobs[key] = string(data)
	return nil
}

type nopCloser struct{ *strings.Reader }

func (nopCloser) Close() error { return nil }

func (a *fakeAudio) Open(ctx context.Context, key string) (io.ReadSeekCloser, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	data, ok := a.blobs[key]
	if !ok {
		return nil, errors.New("no such blob")
	}
	return nopCloser{strings.NewReader(data)}, nil
}

func (a *fakeAudio) Delete(ctx context.Context, key string) error {
	a.mu.Lock()
	defer a.mu.Unlock()
	delete(a.blobs, key)
	a.deleted = append(a.deleted, key)
	return nil
}

func (a *fakeAudio) keys() []string {
	a.mu.Lock()
	defer a.mu.Unlock()
	keys := make([]string, 0, len(a.blobs))
	for k := range a.blobs {
		keys = append(keys, k)
	}
	slices.Sort(keys)
	return keys
}

// emptyCatalog is a real catalogue over a directory that does not exist.
func emptyCatalog() *models.Catalog {
	catalog, err := models.Load("/nonexistent/models")
	if err != nil {
		panic(err)
	}
	return catalog
}

const testJobID = "5b1c0c1e-0000-4000-8000-000000000001"

// newTestAPI returns an API wired to fakes. Tests replace the fields they
// care about before calling Handler.
// testToken is the session of the one user newTestAPI knows, for the
// endpoints that need someone signed in.
const testToken = "test-session"

// noLinks is a links store for tests that make none.
type noLinks struct{}

func (noLinks) Create(context.Context, links.New) (links.Link, string, error) {
	return links.Link{}, "", errors.New("no links in this test")
}
func (noLinks) Working(context.Context, string) ([]links.Link, error) { return nil, nil }
func (noLinks) Open(context.Context, string) (links.Heard, error) {
	return links.Heard{}, links.ErrNoLink
}
func (noLinks) Stop(context.Context, string, string) (string, error) { return "", links.ErrNoLink }
func (noLinks) StopAll(context.Context, string) ([]string, error)    { return nil, nil }

func newTestAPI() *API {
	signedIn := newFakeAccounts()
	signedIn.users["user-test"] = accounts.User{ID: "user-test", DisplayName: "Test"}
	signedIn.sessions[testToken] = "user-test"
	return &API{
		Logger:         slog.New(slog.NewTextHandler(io.Discard, nil)),
		DB:             fakePinger{},
		Jobs:           &fakeJobs{},
		Events:         queue.NewBus(),
		Audio:          &fakeAudio{},
		Models:         emptyCatalog(),
		Wake:           func() {},
		Stopping:       make(chan struct{}),
		MaxUploadBytes: 1 << 20,
		Heartbeat:      time.Hour, // effectively off unless a test lowers it
		CanSpeak:       true,
		Accounts:       signedIn,
		Links:          noLinks{},
		LinkAudio:      &fakeAudio{},
	}
}

func TestHealth(t *testing.T) {
	tests := []struct {
		name       string
		pingErr    error
		wantStatus int
		wantBody   string
	}{
		{"database up", nil, http.StatusOK, `{"status":"ok"}`},
		{"database down", errors.New("connection refused"), http.StatusServiceUnavailable, `{"status":"unavailable"}`},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			a := newTestAPI()
			a.DB = fakePinger{err: tt.pingErr}

			// httptest runs the handler in memory: no port, no network.
			rec := httptest.NewRecorder()
			a.Handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/healthz", nil))

			if rec.Code != tt.wantStatus {
				t.Errorf("status = %d, want %d", rec.Code, tt.wantStatus)
			}
			if got := strings.TrimSpace(rec.Body.String()); got != tt.wantBody {
				t.Errorf("body = %s, want %s", got, tt.wantBody)
			}
		})
	}
}

func TestHealthRejectsOtherMethods(t *testing.T) {
	rec := httptest.NewRecorder()
	newTestAPI().Handler().ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/healthz", nil))

	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, want %d", rec.Code, http.StatusMethodNotAllowed)
	}
}
