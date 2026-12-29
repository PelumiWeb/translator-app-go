package queue

import (
	"context"
	"encoding/binary"
	"errors"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
	"github.com/PelumiWeb/translator-app-go/server/internal/provider/fake"
	"github.com/PelumiWeb/translator-app-go/server/internal/testdb"
)

// The interpreter's speech in a person's voice counts as theirs, against the
// free trial's minutes (ADR 0034, addendum).

func newUser(t *testing.T, db *pgxpool.Pool) string {
	t.Helper()
	var id string
	if err := db.QueryRow(context.Background(), `INSERT INTO users DEFAULT VALUES RETURNING id`).Scan(&id); err != nil {
		t.Fatal(err)
	}
	return id
}

func voiceUsed(t *testing.T, db *pgxpool.Pool, userID string) int {
	t.Helper()
	var ms int
	if err := db.QueryRow(context.Background(), `SELECT coalesce(sum(ms), 0) FROM voice_use WHERE user_id = $1`, userID).Scan(&ms); err != nil {
		t.Fatal(err)
	}
	return ms
}

func TestSpeechStopsWhenTheAllowanceIsUsed(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()
	ada, rosa := newUser(t, db), newUser(t, db)
	since := time.Now().Add(-time.Minute)
	speak := func(user, text, key string) (string, bool, error) {
		allowed := &allowance.Allowance{
			UserID: user, Payer: user, Trial: true, Since: since, Period: allowance.Limits{VoiceMS: 2000},
			Shares: []allowance.Share{{UserID: user, From: since}},
		}
		return store.EnqueueSynthesis(ctx, Synthesis{UserID: user, TargetLang: "es", Text: text, VoiceKey: "voice.wav", Allowance: allowed}, key)
	}

	// Speech not yet made counts at an estimate from its words, so two sent
	// at once cannot both slip under: 4 characters, then 30.
	if _, created, err := speak(ada, "hola", "k1"); err != nil || !created {
		t.Fatalf("first: created = %v, err = %v", created, err)
	}
	second, created, err := speak(ada, strings.Repeat("a", 30), "k2")
	if err != nil || !created {
		t.Fatalf("second: created = %v, err = %v", created, err)
	}
	if got, want := voiceUsed(t, db, ada), 34*msPerCharacter; got != want {
		t.Errorf("used while being made = %d ms, want %d", got, want)
	}
	if _, _, err := speak(ada, "otra", "k3"); !errors.Is(err, allowance.ErrTrial) {
		t.Errorf("past the allowance: err = %v, want allowance.ErrTrial", err)
	}
	var jobs int
	if err := db.QueryRow(ctx, `SELECT count(*) FROM jobs WHERE idempotency_key = 'k3'`).Scan(&jobs); err != nil || jobs != 0 {
		t.Errorf("the refused request left %d jobs (%v)", jobs, err)
	}
	// A repeat of a request let through before gets its job back.
	if again, created, err := speak(ada, strings.Repeat("a", 30), "k2"); err != nil || created || again != second {
		t.Errorf("repeat: %q, created = %v, err = %v; want %q", again, created, err, second)
	}
	// The allowance is Ada's own.
	if _, created, err := speak(rosa, "hola", "k4"); err != nil || !created {
		t.Errorf("someone else: created = %v, err = %v", created, err)
	}
	// Without an allowance, nothing is refused.
	if _, created, err := store.EnqueueSynthesis(ctx, Synthesis{UserID: ada, TargetLang: "es", Text: "hola", VoiceKey: "voice.wav"}, "k5"); err != nil || !created {
		t.Errorf("no allowance: created = %v, err = %v", created, err)
	}
}

func TestMadeSpeechCountsByItsLengthAndFailedSpeechNotAtAll(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()
	ada := newUser(t, db)

	for _, key := range []string{"made", "failed"} {
		if _, _, err := store.EnqueueSynthesis(ctx, Synthesis{UserID: ada, TargetLang: "es", Text: "buenos días", VoiceKey: "voice.wav"}, key); err != nil {
			t.Fatal(err)
		}
	}
	made, err := store.Claim(ctx, testLease)
	if err != nil {
		t.Fatal(err)
	}
	if err := store.CompleteSynthesis(ctx, made, "speech.wav", 1234); err != nil {
		t.Fatalf("CompleteSynthesis: %v", err)
	}
	failed, err := store.Claim(ctx, testLease)
	if err != nil {
		t.Fatal(err)
	}
	if err := store.Fail(ctx, failed, "the engine refused"); err != nil {
		t.Fatalf("Fail: %v", err)
	}

	if got := voiceUsed(t, db, ada); got != 1234 {
		t.Errorf("used = %d ms, want 1234: the speech made, and nothing for the one that failed", got)
	}
	// Neither job is left linked to Ada, so the words are not either.
	var linked int
	if err := db.QueryRow(ctx, `SELECT count(*) FROM jobs WHERE user_id IS NOT NULL`).Scan(&linked); err != nil || linked != 0 {
		t.Errorf("%d jobs still say who asked (%v)", linked, err)
	}
	// A late attempt that lost the job records nothing.
	if err := store.CompleteSynthesis(ctx, made, "late.wav", 999); !errors.Is(err, ErrNotProcessing) {
		t.Errorf("late completion: err = %v, want ErrNotProcessing", err)
	}
	if got := voiceUsed(t, db, ada); got != 1234 {
		t.Errorf("after the late completion, used = %d ms, want 1234", got)
	}
}

func TestPoolCountsTheSpeechItMakesByItsLength(t *testing.T) {
	db := testdb.New(t)
	store := NewStore(db)
	audio := &fakeAudio{}
	ctx := context.Background()
	ada := newUser(t, db)

	id, _, err := store.EnqueueSynthesis(ctx, Synthesis{UserID: ada, TargetLang: "es", Text: "buenos días a todos", VoiceKey: "voice.wav"}, "")
	if err != nil {
		t.Fatal(err)
	}
	startPool(t, store, fake.Provider{}, audio, time.Second)
	waitForStatus(t, db, id, "done")

	key, err := store.ResultAudio(ctx, id)
	if err != nil {
		t.Fatal(err)
	}
	want, ok := wavMS(audio.blob(key))
	if !ok || want == 0 {
		t.Fatalf("the fake engine's speech has no length: %d, %v", want, ok)
	}
	if got := voiceUsed(t, db, ada); got != want {
		t.Errorf("used = %d ms, want the speech's %d", got, want)
	}
}

// wav builds a WAV file of 16 kHz, 16-bit mono sound with ms of silence, and
// any extra chunks between its "fmt " and "data" chunks.
func wav(ms int, extra ...[]byte) []byte {
	const bytesPerSecond = 32_000
	data := make([]byte, ms*bytesPerSecond/1000)
	chunk := func(id string, body []byte) []byte {
		b := binary.LittleEndian.AppendUint32([]byte(id), uint32(len(body)))
		b = append(b, body...)
		if len(body)%2 == 1 {
			b = append(b, 0)
		}
		return b
	}
	format := binary.LittleEndian.AppendUint16(nil, 1)                // PCM
	format = binary.LittleEndian.AppendUint16(format, 1)              // channels
	format = binary.LittleEndian.AppendUint32(format, 16_000)         // samples per second
	format = binary.LittleEndian.AppendUint32(format, bytesPerSecond) // bytes per second
	format = binary.LittleEndian.AppendUint16(format, 2)              // bytes per frame
	format = binary.LittleEndian.AppendUint16(format, 16)             // bits per sample
	body := append([]byte("WAVE"), chunk("fmt ", format)...)
	for _, e := range extra {
		body = append(body, e...)
	}
	body = append(body, chunk("data", data)...)
	return append(binary.LittleEndian.AppendUint32([]byte("RIFF"), uint32(len(body))), body...)
}

func TestTheLengthOfAWAVFile(t *testing.T) {
	// An odd-sized chunk before the sound: it is padded to an even size.
	list := append(binary.LittleEndian.AppendUint32([]byte("LIST"), 3), 'a', 'b', 'c', 0)
	cut := wav(1000)
	cut = cut[:len(cut)-16_000] // a header that claims a second, over half of one

	tests := []struct {
		name   string
		file   []byte
		wantMS int
		wantOK bool
	}{
		{"the usual header", wav(1500), 1500, true},
		{"a chunk before the sound", wav(250, list), 250, true},
		{"cut short", cut, 500, true},
		{"no sound", wav(0), 0, true},
		{"not a WAV file", []byte("ID3 an mp3 perhaps"), 0, false},
		{"no format chunk", append([]byte("RIFF\x10\x00\x00\x00WAVE"), []byte("data\x04\x00\x00\x00abcd")...), 0, false},
		{"empty", nil, 0, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			ms, ok := wavMS(tt.file)
			if ms != tt.wantMS || ok != tt.wantOK {
				t.Errorf("wavMS = %d, %v; want %d, %v", ms, ok, tt.wantMS, tt.wantOK)
			}
		})
	}

	// What cannot be read is estimated from its words, as speech not yet made is.
	if got := speechMS([]byte("not a WAV"), "días"); got != 4*msPerCharacter {
		t.Errorf("speechMS of an unreadable file = %d, want %d", got, 4*msPerCharacter)
	}
	if got := speechMS(wav(700), "días"); got != 700 {
		t.Errorf("speechMS = %d, want 700", got)
	}
}

func TestEventTypesOfSpeechAreUnchanged(t *testing.T) {
	// Counting speech changes nothing the phone sees of the job.
	db := testdb.New(t)
	store := NewStore(db)
	ctx := context.Background()
	id, _, err := store.EnqueueSynthesis(ctx, Synthesis{UserID: newUser(t, db), TargetLang: "es", Text: "hola", VoiceKey: "voice.wav"}, "")
	if err != nil {
		t.Fatal(err)
	}
	job, err := store.Claim(ctx, testLease)
	if err != nil {
		t.Fatal(err)
	}
	if err := store.CompleteSynthesis(ctx, job, "speech.wav", 300); err != nil {
		t.Fatal(err)
	}
	events, err := store.Events(ctx, id, 0)
	if err != nil {
		t.Fatal(err)
	}
	if got := eventTypes(events); !slices.Equal(got, []string{"queued", "processing", "done"}) {
		t.Errorf("event types = %v", got)
	}
}
