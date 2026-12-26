package queue

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/PelumiWeb/translator-app-go/server/internal/provider"
	"github.com/PelumiWeb/translator-app-go/server/internal/provider/fake"
	"github.com/PelumiWeb/translator-app-go/server/internal/testdb"
)

// providerFunc lets a test write a Provider as a plain function, the same
// trick http.HandlerFunc uses for handlers.
type providerFunc func(ctx context.Context, onPartial func(string)) (provider.Result, error)

func (f providerFunc) Transcribe(ctx context.Context, _ io.Reader, _ provider.Options, onPartial func(string)) (provider.Result, error) {
	return f(ctx, onPartial)
}

// fakeAudio is an in-memory AudioStore. Opening a key nobody stored gives
// three seconds of silence, enough to stand for an upload.
type fakeAudio struct {
	mu      sync.Mutex
	blobs   map[string][]byte
	deleted []string
}

// readSeekNopCloser gives a bytes.Reader the Close method the interface wants.
type readSeekNopCloser struct{ *bytes.Reader }

func (readSeekNopCloser) Close() error { return nil }

func (a *fakeAudio) Open(ctx context.Context, key string) (io.ReadSeekCloser, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if data, ok := a.blobs[key]; ok {
		return readSeekNopCloser{bytes.NewReader(data)}, nil
	}
	return readSeekNopCloser{bytes.NewReader(make([]byte, 3*16_000*2))}, nil
}

func (a *fakeAudio) Put(ctx context.Context, key string, r io.Reader) error {
	data, err := io.ReadAll(r)
	if err != nil {
		return err
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.blobs == nil {
		a.blobs = map[string][]byte{}
	}
	a.blobs[key] = data
	return nil
}

func (a *fakeAudio) Delete(ctx context.Context, key string) error {
	a.mu.Lock()
	defer a.mu.Unlock()
	delete(a.blobs, key)
	a.deleted = append(a.deleted, key)
	return nil
}

func (a *fakeAudio) deletedKeys() []string {
	a.mu.Lock()
	defer a.mu.Unlock()
	return slices.Clone(a.deleted)
}

func (a *fakeAudio) blob(key string) []byte {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.blobs[key]
}

// startPool runs a pool in the background and returns a function that stops
// it and waits for Run to return.
func startPool(t *testing.T, store *Store, p provider.Provider, audio AudioStore, grace time.Duration) (stop func()) {
	t.Helper()
	return startPoolWith(t, store, p, audio, Config{Lease: testLease, ShutdownGrace: grace})
}

// startPoolWith is startPool for tests that need their own lease or sweep
// timing. It fills in the settings every test shares.
func startPoolWith(t *testing.T, store *Store, p provider.Provider, audio AudioStore, cfg Config) (stop func()) {
	t.Helper()
	return startPoolWithSynthesizer(t, store, p, fake.Synthesizer{}, audio, cfg)
}

// startPoolWithSynthesizer is startPoolWith with a voice engine of the test's
// choosing, nil included.
func startPoolWithSynthesizer(t *testing.T, store *Store, p provider.Provider, s provider.Synthesizer, audio AudioStore, cfg Config) (stop func()) {
	t.Helper()
	return startPoolWithDeliverer(t, store, p, s, nil, audio, cfg)
}

// startPoolWithDeliverer is startPoolWithSynthesizer with a deliverer of room
// messages too.
func startPoolWithDeliverer(t *testing.T, store *Store, p provider.Provider, s provider.Synthesizer, d Deliverer, audio AudioStore, cfg Config) (stop func()) {
	t.Helper()
	cfg.Workers = 2
	cfg.PollInterval = 10 * time.Millisecond
	// Retries almost at once, so tests of retrying finish in milliseconds.
	cfg.Backoff = func(int) time.Duration { return 5 * time.Millisecond }
	pool := NewPool(store, p, s, d, audio, slog.New(slog.NewTextHandler(io.Discard, nil)), cfg)

	ctx, cancel := context.WithCancel(context.Background())
	stopped := make(chan struct{})
	go func() {
		pool.Run(ctx)
		close(stopped)
	}()

	stop = func() {
		cancel()
		select {
		case <-stopped:
		case <-time.After(5 * time.Second):
			t.Fatal("pool did not stop within 5s")
		}
	}
	// If the test fails before calling stop, still shut the pool down.
	// Calling stop twice is harmless.
	t.Cleanup(stop)
	return stop
}

type jobRow struct {
	Status     string
	Attempts   int
	Locked     bool
	ResultText *string // pointer because the column is NULL until the job is done
	LastError  *string
}

func readJob(t *testing.T, db *pgxpool.Pool, id string) jobRow {
	t.Helper()
	var row jobRow
	err := db.QueryRow(context.Background(), `
		SELECT status, attempts, locked_until IS NOT NULL, result_text, last_error
		FROM jobs WHERE id = $1`, id,
	).Scan(&row.Status, &row.Attempts, &row.Locked, &row.ResultText, &row.LastError)
	if err != nil {
		t.Fatalf("reading job: %v", err)
	}
	return row
}

// waitForStatus polls instead of sleeping a fixed time, so the test is as
// fast as the code and does not flake on a slow machine.
func waitForStatus(t *testing.T, db *pgxpool.Pool, id, want string) jobRow {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for {
		row := readJob(t, db, id)
		if row.Status == want {
			return row
		}
		if time.Now().After(deadline) {
			t.Fatalf("job status = %q after 5s, want %q", row.Status, want)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestPoolProcessesJobToDone(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()

	id, err := store.Enqueue(ctx, "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPool(t, store, fake.Provider{Text: "hello brave world"}, audio, time.Second)

	row := waitForStatus(t, db, id, "done")
	if row.ResultText == nil || *row.ResultText != "hello brave world" {
		t.Errorf("result_text = %v, want %q", row.ResultText, "hello brave world")
	}
	if row.Locked {
		t.Error("locked_until is still set on a finished job")
	}

	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	wantTypes := []string{"queued", "processing", "partial", "partial", "partial", "done"}
	if got := eventTypes(events); !slices.Equal(got, wantTypes) {
		t.Errorf("event types = %v, want %v", got, wantTypes)
	}
	for i, e := range events {
		if e.Seq != i+1 {
			t.Errorf("event %d has seq %d, want %d", i, e.Seq, i+1)
		}
	}
	// Decode rather than compare strings: Postgres reformats stored JSON.
	var done struct{ Text, Language string }
	if err := json.Unmarshal(events[len(events)-1].Payload, &done); err != nil {
		t.Fatalf("decoding done payload: %v", err)
	}
	if done.Text != "hello brave world" || done.Language != "en" {
		t.Errorf("done payload = %+v", done)
	}

	if got := audio.deletedKeys(); !slices.Equal(got, []string{"clip.wav"}) {
		t.Errorf("deleted audio = %v, want [clip.wav]", got)
	}
}

// The fake provider fails the first two attempts, as a provider having a bad
// minute would, and the job still ends up done.
func TestPoolRetriesTemporaryFailures(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()

	id, err := store.Enqueue(ctx, "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPool(t, store, fake.Provider{Text: "third time lucky", FailAttempts: 2}, audio, time.Second)

	row := waitForStatus(t, db, id, "done")
	if row.Attempts != 3 {
		t.Errorf("attempts = %d, want 3", row.Attempts)
	}
	if row.ResultText == nil || *row.ResultText != "third time lucky" {
		t.Errorf("result_text = %v", row.ResultText)
	}

	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	wantTypes := []string{
		"queued",
		"processing", "queued", // attempt 1 fails, retry scheduled
		"processing", "queued", // attempt 2 fails, retry scheduled
		"processing", "partial", "partial", "partial", "done",
	}
	if got := eventTypes(events); !slices.Equal(got, wantTypes) {
		t.Errorf("event types = %v, want %v", got, wantTypes)
	}

	// The audio has to survive the failed attempts and go only at the end.
	if got := audio.deletedKeys(); !slices.Equal(got, []string{"clip.wav"}) {
		t.Errorf("deleted audio = %v, want [clip.wav] exactly once", got)
	}
}

func TestPoolGivesUpAfterMaxAttempts(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()

	id, err := store.Enqueue(ctx, "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPool(t, store, fake.Provider{Err: errors.New("provider exploded")}, audio, time.Second)

	row := waitForStatus(t, db, id, "failed")
	if row.Attempts != 3 {
		t.Errorf("attempts = %d, want 3 (the default max_attempts)", row.Attempts)
	}
	if row.LastError == nil || *row.LastError != "provider exploded" {
		t.Errorf("last_error = %v, want %q", row.LastError, "provider exploded")
	}

	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	wantTypes := []string{"queued", "processing", "queued", "processing", "queued", "processing", "error"}
	if got := eventTypes(events); !slices.Equal(got, wantTypes) {
		t.Errorf("event types = %v, want %v", got, wantTypes)
	}
	if got := audio.deletedKeys(); !slices.Equal(got, []string{"clip.wav"}) {
		t.Errorf("deleted audio = %v, want [clip.wav]", got)
	}
}

func TestPoolDoesNotRetryPermanentFailures(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()

	id, err := store.Enqueue(ctx, "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	bad := fake.Provider{Err: provider.Permanent(errors.New("audio is not speech"))}
	startPool(t, store, bad, &fakeAudio{}, time.Second)

	row := waitForStatus(t, db, id, "failed")
	if row.Attempts != 1 {
		t.Errorf("attempts = %d, want 1: a permanent failure must not be retried", row.Attempts)
	}
	if row.LastError == nil || *row.LastError != "audio is not speech" {
		t.Errorf("last_error = %v", row.LastError)
	}

	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	wantTypes := []string{"queued", "processing", "error"}
	if got := eventTypes(events); !slices.Equal(got, wantTypes) {
		t.Errorf("event types = %v, want %v", got, wantTypes)
	}
}

// Audio that cannot be opened will not appear on a later attempt either.
func TestPoolDoesNotRetryWhenTheAudioIsMissing(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)

	id, err := store.Enqueue(context.Background(), "en", "gone.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPool(t, store, fake.Provider{Text: "never reached"}, missingAudio{}, time.Second)

	row := waitForStatus(t, db, id, "failed")
	if row.Attempts != 1 {
		t.Errorf("attempts = %d, want 1", row.Attempts)
	}
}

type missingAudio struct{}

func (missingAudio) Open(ctx context.Context, key string) (io.ReadSeekCloser, error) {
	return nil, fmt.Errorf("opening blob %s: %w", key, fs.ErrNotExist)
}
func (missingAudio) Put(context.Context, string, io.Reader) error { return nil }
func (missingAudio) Delete(context.Context, string) error         { return nil }

// A job that finishes inside the grace period is not interrupted.
func TestPoolShutdownLetsRunningJobFinish(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)

	started := make(chan struct{})
	finish := make(chan struct{})
	slow := providerFunc(func(ctx context.Context, _ func(string)) (provider.Result, error) {
		close(started)
		select {
		case <-finish:
			return provider.Result{Text: "made it", Language: "en"}, nil
		case <-ctx.Done():
			return provider.Result{}, ctx.Err()
		}
	})

	id, err := store.Enqueue(context.Background(), "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	stop := startPool(t, store, slow, &fakeAudio{}, 5*time.Second)

	<-started
	// Let the job finish shortly after shutdown has begun.
	time.AfterFunc(50*time.Millisecond, func() { close(finish) })
	stop()

	if row := readJob(t, db, id); row.Status != "done" {
		t.Errorf("status = %q, want done", row.Status)
	}
}

// A job still running when the grace period ends goes back to the queue
// untouched, ready for the next server start.
func TestPoolShutdownReleasesJobAfterGrace(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}

	started := make(chan struct{})
	stuck := providerFunc(func(ctx context.Context, _ func(string)) (provider.Result, error) {
		close(started)
		<-ctx.Done() // only stops when its context is cancelled
		return provider.Result{}, ctx.Err()
	})

	id, err := store.Enqueue(context.Background(), "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	stop := startPool(t, store, stuck, audio, 50*time.Millisecond)

	<-started
	stop()

	row := readJob(t, db, id)
	if row.Status != "queued" || row.Attempts != 0 || row.Locked {
		t.Errorf("job = %+v; want status queued, attempts 0, not locked", row)
	}
	if got := audio.deletedKeys(); len(got) != 0 {
		t.Errorf("deleted audio = %v; a released job must keep its audio", got)
	}

	events, err := store.Events(context.Background(), id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	wantTypes := []string{"queued", "processing", "queued"}
	if got := eventTypes(events); !slices.Equal(got, wantTypes) {
		t.Errorf("event types = %v, want %v", got, wantTypes)
	}
}

// A worker claims a job and is never heard from again. Here that worker is
// the test itself: it claims and then does nothing.
func TestPoolRecoversAJobFromAWorkerThatDied(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()

	id, err := store.Enqueue(ctx, "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	if _, err := store.Claim(ctx, 50*time.Millisecond); err != nil {
		t.Fatalf("Claim by the worker that will die: %v", err)
	}

	startPoolWith(t, store, fake.Provider{Text: "rescued"}, &fakeAudio{}, Config{
		Lease:         testLease,
		ShutdownGrace: time.Second,
		SweepInterval: 20 * time.Millisecond,
	})

	row := waitForStatus(t, db, id, "done")
	if row.Attempts != 2 {
		t.Errorf("attempts = %d, want 2: the lost attempt and the rescue", row.Attempts)
	}
	if row.ResultText == nil || *row.ResultText != "rescued" {
		t.Errorf("result_text = %v", row.ResultText)
	}
}

// A job that takes several times longer than the lease must still run once:
// the heartbeat keeps the lease alive, so the sweeper never sees it as dead.
func TestPoolKeepsTheLeaseOfALongJobAlive(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)

	var calls atomic.Int32
	slow := providerFunc(func(ctx context.Context, _ func(string)) (provider.Result, error) {
		calls.Add(1)
		select {
		case <-time.After(600 * time.Millisecond): // four leases long
			return provider.Result{Text: "slow but steady", Language: "en"}, nil
		case <-ctx.Done():
			return provider.Result{}, ctx.Err()
		}
	})

	id, err := store.Enqueue(context.Background(), "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPoolWith(t, store, slow, &fakeAudio{}, Config{
		Lease:         150 * time.Millisecond,
		ShutdownGrace: time.Second,
		SweepInterval: 20 * time.Millisecond,
	})

	row := waitForStatus(t, db, id, "done")
	if row.Attempts != 1 {
		t.Errorf("attempts = %d, want 1: the job was taken away from a live worker", row.Attempts)
	}
	if got := calls.Load(); got != 1 {
		t.Errorf("the provider ran %d times, want 1", got)
	}
}

// If the job has been given to someone else, the worker stops and leaves it
// alone: no status change, no event, and the audio stays for the new owner.
func TestPoolAbandonsAJobItNoLongerOwns(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()

	started := make(chan struct{})
	cancelled := make(chan struct{})
	stuck := providerFunc(func(ctx context.Context, _ func(string)) (provider.Result, error) {
		close(started)
		<-ctx.Done()
		close(cancelled)
		return provider.Result{}, ctx.Err()
	})

	id, err := store.Enqueue(ctx, "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPoolWith(t, store, stuck, audio, Config{
		Lease:         90 * time.Millisecond, // heartbeat every 30 ms
		ShutdownGrace: time.Second,
		SweepInterval: time.Hour, // keep the sweeper out of this test
	})
	<-started

	// Another worker takes the job over: same effect as an expired lease
	// followed by a new claim, done directly so the pool cannot claim it.
	if _, err := db.Exec(ctx, "UPDATE jobs SET attempts = attempts + 1 WHERE id = $1", id); err != nil {
		t.Fatalf("simulating a takeover: %v", err)
	}

	select {
	case <-cancelled:
	case <-time.After(2 * time.Second):
		t.Fatal("the worker kept running a job it no longer owns")
	}
	time.Sleep(50 * time.Millisecond) // time for a wrong write to happen, if there is one

	row := readJob(t, db, id)
	if row.Status != "processing" || row.Attempts != 2 {
		t.Errorf("job = %+v; want it untouched: processing, attempts 2", row)
	}
	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	if got := eventTypes(events); !slices.Equal(got, []string{"queued", "processing"}) {
		t.Errorf("event types = %v; the stale worker must add none", got)
	}
	if got := audio.deletedKeys(); len(got) != 0 {
		t.Errorf("deleted audio = %v; it belongs to the new owner", got)
	}
}

// --- synthesis jobs: the same queue, a different kind of work ---

func enqueueSynthesis(t *testing.T, store *Store, text string) string {
	t.Helper()
	id, _, err := store.EnqueueSynthesis(context.Background(), Synthesis{TargetLang: "es", Text: text, VoiceKey: "voice.wav"}, "")
	if err != nil {
		t.Fatalf("EnqueueSynthesis: %v", err)
	}
	return id
}

func TestPoolSynthesizesSpeechAndStoresTheAudio(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()

	id := enqueueSynthesis(t, store, "buenos días a todos")
	startPool(t, store, fake.Provider{}, audio, time.Second)
	waitForStatus(t, db, id, "done")

	key, err := store.ResultAudio(ctx, id)
	if err != nil {
		t.Fatalf("ResultAudio: %v", err)
	}
	speech := audio.blob(key)
	if len(speech) < 44 || string(speech[0:4]) != "RIFF" {
		t.Fatalf("the stored result is not a WAV file (%d bytes)", len(speech))
	}

	// The voice sample has served its purpose; the speech must stay until fetched.
	if got := audio.deletedKeys(); !slices.Equal(got, []string{"voice.wav"}) {
		t.Errorf("deleted = %v, want only the voice sample", got)
	}

	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatalf("Events: %v", err)
	}
	if got := eventTypes(events); !slices.Equal(got, []string{"queued", "processing", "done"}) {
		t.Errorf("event types = %v", got)
	}
}

// Both kinds of job share the queue, the workers and the rules.
func TestPoolRunsBothKindsOfJobSideBySide(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)

	speech := enqueueSynthesis(t, store, "hola")
	transcript, err := store.Enqueue(context.Background(), "en", "clip.wav")
	if err != nil {
		t.Fatalf("Enqueue: %v", err)
	}
	startPool(t, store, fake.Provider{Text: "hello"}, &fakeAudio{}, time.Second)

	if row := waitForStatus(t, db, transcript, "done"); row.ResultText == nil || *row.ResultText != "hello" {
		t.Errorf("transcription result = %v, want hello", row.ResultText)
	}
	waitForStatus(t, db, speech, "done")
	if _, err := store.ResultAudio(context.Background(), speech); err != nil {
		t.Errorf("ResultAudio: %v", err)
	}
	// A transcription has no audio to fetch.
	if _, err := store.ResultAudio(context.Background(), transcript); !errors.Is(err, ErrJobNotFound) {
		t.Errorf("ResultAudio of a transcription: error = %v, want ErrJobNotFound", err)
	}
}

func TestPoolFailsSynthesisAtOnceWhenTheRequestCannotBeServed(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	// Half a second of voice: the engine refuses, and would refuse again.
	if err := audio.Put(t.Context(), "voice.wav", bytes.NewReader(make([]byte, 16_000))); err != nil {
		t.Fatal(err)
	}

	id := enqueueSynthesis(t, store, "hola")
	startPool(t, store, fake.Provider{}, audio, time.Second)

	row := waitForStatus(t, db, id, "failed")
	if row.Attempts != 1 {
		t.Errorf("attempts = %d, want 1: a permanent failure must not be retried", row.Attempts)
	}
	if row.LastError == nil || *row.LastError != "the voice sample is too short to imitate" {
		t.Errorf("last_error = %v", row.LastError)
	}
	if _, err := store.ResultAudio(context.Background(), id); !errors.Is(err, ErrNotReady) {
		t.Errorf("ResultAudio of a failed job: error = %v, want ErrNotReady", err)
	}
}

func TestPoolFailsSynthesisAtOnceWithoutAVoiceEngine(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	if err := audio.Put(t.Context(), "voice.wav", bytes.NewReader(make([]byte, 64_000))); err != nil {
		t.Fatal(err)
	}

	id := enqueueSynthesis(t, store, "hola")
	startPoolWithSynthesizer(t, store, fake.Provider{}, nil, audio, Config{Lease: testLease, ShutdownGrace: time.Second})

	row := waitForStatus(t, db, id, "failed")
	if row.Attempts != 1 {
		t.Errorf("attempts = %d, want 1: no attempt can succeed, so none is retried", row.Attempts)
	}
	if row.LastError == nil || *row.LastError != "this server has no voice engine" {
		t.Errorf("last_error = %v", row.LastError)
	}
}

func TestPoolDeletesGeneratedAudioAfterItsTimeIsUp(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()

	id := enqueueSynthesis(t, store, "hola")
	startPoolWith(t, store, fake.Provider{}, audio, Config{
		Lease:         testLease,
		ShutdownGrace: time.Second,
		SweepInterval: 20 * time.Millisecond,
		ResultTTL:     150 * time.Millisecond,
	})
	waitForStatus(t, db, id, "done")
	key, err := store.ResultAudio(ctx, id)
	if err != nil {
		t.Fatalf("ResultAudio right after the job: %v", err)
	}

	// Once the time is up the audio goes, from the table and from storage.
	deadline := time.Now().Add(5 * time.Second)
	for {
		if _, err := store.ResultAudio(ctx, id); errors.Is(err, ErrNotReady) {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("the result was still available 5s after its time was up")
		}
		time.Sleep(20 * time.Millisecond)
	}
	// The row is cleared first and the file a moment after; allow for that.
	for audio.blob(key) != nil {
		if time.Now().After(deadline) {
			t.Fatal("the audio file was not deleted")
		}
		time.Sleep(10 * time.Millisecond)
	}
}

// fakeDeliverer records what it is asked to deliver, failing with errs[attempt-1]
// while there is one.
type fakeDeliverer struct {
	mu        sync.Mutex
	errs      []error
	delivered []string // "message lang attempt"
	failed    []string // "message lang: reason"
	pushes    []string // "message lang"
	reports   []string // report IDs
	notices   []string // what the owner was told
}

func (d *fakeDeliverer) Deliver(_ context.Context, messageID, lang string, attempt int) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.delivered = append(d.delivered, fmt.Sprintf("%s %s %d", messageID, lang, attempt))
	if attempt <= len(d.errs) {
		return d.errs[attempt-1]
	}
	return nil
}

func (d *fakeDeliverer) DeliveryFailed(_ context.Context, messageID, lang, reason string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.failed = append(d.failed, messageID+" "+lang+": "+reason)
	return nil
}

// Push fails with errs, one per call, like Deliver.
func (d *fakeDeliverer) Push(_ context.Context, messageID, lang string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.pushes = append(d.pushes, messageID+" "+lang)
	if len(d.pushes) <= len(d.errs) {
		return d.errs[len(d.pushes)-1]
	}
	return nil
}

// NotifyReport fails with errs, one per call, like Deliver.
func (d *fakeDeliverer) NotifyReport(_ context.Context, reportID string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.reports = append(d.reports, reportID)
	if len(d.reports) <= len(d.errs) {
		return d.errs[len(d.reports)-1]
	}
	return nil
}

func (d *fakeDeliverer) NotifyOwner(_ context.Context, _, text string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.notices = append(d.notices, text)
	return nil
}

func (d *fakeDeliverer) noticeCalls() []string {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Clone(d.notices)
}

func (d *fakeDeliverer) reportCalls() []string {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Clone(d.reports)
}

func (d *fakeDeliverer) pushCalls() []string {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Clone(d.pushes)
}

func (d *fakeDeliverer) calls() (delivered, failed []string) {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Clone(d.delivered), slices.Clone(d.failed)
}

// enqueueDelivery adds a message from a new user in a new room, and a job to
// deliver it in Spanish.
func enqueueDelivery(t *testing.T, db *pgxpool.Pool, store *Store) (jobID, messageID string) {
	t.Helper()
	return enqueueForSpanish(t, db, store, store.EnqueueDeliveries)
}

// enqueueForSpanish adds a message from a new user in a new room, and a job
// for it in Spanish, added by enqueue.
func enqueueForSpanish(t *testing.T, db *pgxpool.Pool, store *Store,
	enqueue func(ctx context.Context, tx pgx.Tx, messageID string, langs []string) error,
) (jobID, messageID string) {
	t.Helper()
	ctx := context.Background()
	err := db.QueryRow(ctx, `
		WITH u AS (INSERT INTO users DEFAULT VALUES RETURNING id),
		     r AS (INSERT INTO rooms DEFAULT VALUES RETURNING id)
		INSERT INTO messages (room_id, sender_id, lang, transcript, audio_key, duration_ms)
		SELECT r.id, u.id, 'en', 'hello', 'message.wav', 1000 FROM u, r
		RETURNING id`,
	).Scan(&messageID)
	if err != nil {
		t.Fatal(err)
	}
	err = pgx.BeginFunc(ctx, db, func(tx pgx.Tx) error {
		return enqueue(ctx, tx, messageID, []string{"es"})
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := db.QueryRow(ctx, `SELECT id FROM jobs WHERE message_id = $1`, messageID).Scan(&jobID); err != nil {
		t.Fatal(err)
	}
	return jobID, messageID
}

func TestPoolDeliversARoomMessage(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	deliverer := &fakeDeliverer{errs: []error{errors.New("translation service busy")}}

	id, message := enqueueDelivery(t, db, store)
	startPoolWithDeliverer(t, store, fake.Provider{}, nil, deliverer, audio, Config{Lease: testLease, ShutdownGrace: time.Second})

	row := waitForStatus(t, db, id, "done")
	if row.Attempts != 2 {
		t.Errorf("attempts = %d, want 2: the first failure was temporary", row.Attempts)
	}
	delivered, failed := deliverer.calls()
	if want := []string{message + " es 1", message + " es 2"}; !slices.Equal(delivered, want) {
		t.Errorf("delivered = %v, want %v", delivered, want)
	}
	if len(failed) != 0 {
		t.Errorf("failed = %v, want none", failed)
	}
	// A delivery has no audio of its own to clean up.
	if got := audio.deletedKeys(); len(got) != 0 {
		t.Errorf("deleted = %v, want nothing", got)
	}
}

func TestPoolTellsTheDelivererWhenADeliveryFailsForGood(t *testing.T) {
	tests := []struct {
		name         string
		errs         []error
		wantAttempts int
	}{
		{"a permanent failure, at once", []error{provider.Permanent(errors.New("unsupported language pair"))}, 1},
		{"temporary failures, after the last attempt", []error{errors.New("busy"), errors.New("busy"), errors.New("still busy")}, 3},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			db := testdb.New(t)
			store := NewStore(db)
			deliverer := &fakeDeliverer{errs: tt.errs}

			id, message := enqueueDelivery(t, db, store)
			startPoolWithDeliverer(t, store, fake.Provider{}, nil, deliverer, &fakeAudio{}, Config{Lease: testLease, ShutdownGrace: time.Second})

			row := waitForStatus(t, db, id, "failed")
			if row.Attempts != tt.wantAttempts {
				t.Errorf("attempts = %d, want %d", row.Attempts, tt.wantAttempts)
			}
			_, failed := deliverer.calls()
			last := tt.errs[len(tt.errs)-1].Error()
			if want := []string{message + " es: " + last}; !slices.Equal(failed, want) {
				t.Errorf("failed = %v, want %v", failed, want)
			}
		})
	}
}

func TestPoolSendsPushes(t *testing.T) {
	tests := []struct {
		name         string
		errs         []error
		wantStatus   string
		wantAttempts int
	}{
		{"after a temporary failure", []error{errors.New("APNs busy")}, "done", 2},
		{"not again after a permanent one", []error{provider.Permanent(errors.New("bad topic"))}, "failed", 1},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			db := testdb.New(t)
			store := NewStore(db)
			deliverer := &fakeDeliverer{errs: tt.errs}

			id, message := enqueueForSpanish(t, db, store, store.EnqueuePushes)
			startPoolWithDeliverer(t, store, fake.Provider{}, nil, deliverer, &fakeAudio{}, Config{Lease: testLease, ShutdownGrace: time.Second})

			row := waitForStatus(t, db, id, tt.wantStatus)
			if row.Attempts != tt.wantAttempts {
				t.Errorf("attempts = %d, want %d", row.Attempts, tt.wantAttempts)
			}
			if got := deliverer.pushCalls(); len(got) != tt.wantAttempts || got[0] != message+" es" {
				t.Errorf("pushes = %v", got)
			}
			// A failed push leaves the message as it is: it was delivered.
			if delivered, failed := deliverer.calls(); len(delivered)+len(failed) != 0 {
				t.Errorf("delivered = %v, failed = %v, want neither", delivered, failed)
			}
		})
	}
}

func TestPoolTellsTheOwnerOfAReport(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()
	deliverer := &fakeDeliverer{errs: []error{errors.New("APNs busy")}}

	var reportID string
	err := db.QueryRow(ctx,
		`INSERT INTO reports (reported, reason) VALUES ('@someone', 'spam') RETURNING id`,
	).Scan(&reportID)
	if err != nil {
		t.Fatal(err)
	}
	if err := pgx.BeginFunc(ctx, db, func(tx pgx.Tx) error {
		return store.EnqueueReportNotice(ctx, tx, reportID)
	}); err != nil {
		t.Fatal(err)
	}
	var id string
	if err := db.QueryRow(ctx, `SELECT id FROM jobs WHERE report_id = $1`, reportID).Scan(&id); err != nil {
		t.Fatal(err)
	}
	startPoolWithDeliverer(t, store, fake.Provider{}, nil, deliverer, &fakeAudio{}, Config{Lease: testLease, ShutdownGrace: time.Second})

	row := waitForStatus(t, db, id, "done")
	if row.Attempts != 2 {
		t.Errorf("attempts = %d, want 2: the first failure was temporary", row.Attempts)
	}
	if got, want := deliverer.reportCalls(), []string{reportID, reportID}; !slices.Equal(got, want) {
		t.Errorf("reports = %v, want %v", got, want)
	}
}

func TestPoolPostponesWithoutCountingTheAttempt(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	wait := provider.Postpone(provider.ErrBudgetSpent, 20*time.Millisecond)
	// More postponements than a job has attempts: waiting never fails it.
	deliverer := &waitingDeliverer{err: wait, times: 5}

	id, _ := enqueueDelivery(t, db, store)
	startPoolWithDeliverer(t, store, fake.Provider{}, nil, deliverer, &fakeAudio{}, Config{Lease: testLease, ShutdownGrace: time.Second})

	if row := waitForStatus(t, db, id, "done"); row.Attempts != 1 {
		t.Errorf("attempts = %d, want 1: postponements do not count", row.Attempts)
	}
	if delivered, failed := deliverer.calls(); len(delivered) != 6 || len(failed) != 0 {
		t.Errorf("delivered %d times, failed = %v; want 6 tries and no failure", len(delivered), failed)
	}
}

// waitingDeliverer fails its first calls with err, whatever the attempt.
type waitingDeliverer struct {
	fakeDeliverer
	err   error
	times int
}

func (d *waitingDeliverer) Deliver(ctx context.Context, messageID, lang string, attempt int) error {
	_ = d.fakeDeliverer.Deliver(ctx, messageID, lang, attempt)
	if delivered, _ := d.calls(); len(delivered) <= d.times {
		return d.err
	}
	return nil
}

func TestPoolTellsTheOwner(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()
	if err := pgx.BeginFunc(ctx, db, func(tx pgx.Tx) error {
		return store.EnqueueOwnerNotice(ctx, tx, "Groq has used 80%")
	}); err != nil {
		t.Fatal(err)
	}
	var id string
	if err := db.QueryRow(ctx, `SELECT id FROM jobs`).Scan(&id); err != nil {
		t.Fatal(err)
	}
	deliverer := &fakeDeliverer{}
	startPoolWithDeliverer(t, store, fake.Provider{}, nil, deliverer, &fakeAudio{}, Config{Lease: testLease, ShutdownGrace: time.Second})
	waitForStatus(t, db, id, "done")
	if got := deliverer.noticeCalls(); !slices.Equal(got, []string{"Groq has used 80%"}) {
		t.Errorf("notices = %q", got)
	}
}
