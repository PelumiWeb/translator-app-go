package rooms

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
	"github.com/PelumiWeb/translator-app-go/server/internal/testdb"
)

func newLimitedWorld(t *testing.T, limits Limits) world {
	t.Helper()
	db := testdb.New(t)
	return world{db: db, accounts: accounts.NewStore(db), rooms: NewStore(db, queue.NewStore(db), limits)}
}

func voiceNote(room, sender string, ms int, key string) NewMessage {
	return NewMessage{RoomID: room, SenderID: sender, Lang: "en", Transcript: "hello", AudioKey: key + ".wav", DurationMS: ms, IdempotencyKey: key}
}

func textMessage(room, sender, key string) NewMessage {
	return NewMessage{RoomID: room, SenderID: sender, Kind: KindText, Lang: "en", Transcript: "hello", IdempotencyKey: key}
}

// trialOf is the allowance of someone in the free trial since a moment.
func trialOf(userID string, since time.Time, cap Limits) *allowance.Allowance {
	return &allowance.Allowance{
		UserID: userID, Payer: userID, Trial: true, Since: since, Period: cap,
		Shares: []allowance.Share{{UserID: userID, From: since}},
	}
}

func TestSendingStopsAtTheDailyLimit(t *testing.T) {
	cases := []struct {
		name    string
		limits  Limits
		allowed []NewMessage // sent in order, all accepted
		refused NewMessage
		want    error
		other   NewMessage // of the other kind, still accepted after the refusal
	}{
		{
			name:    "voice notes, by their length",
			limits:  Limits{VoiceMS: 5000, Texts: 100},
			allowed: []NewMessage{voiceNote("", "", 2000, "v1"), voiceNote("", "", 3000, "v2")},
			refused: voiceNote("", "", 1, "v3"),
			want:    ErrVoiceLimit,
			other:   textMessage("", "", "t1"),
		},
		{
			name:    "a voice note that would go past it",
			limits:  Limits{VoiceMS: 5000, Texts: 100},
			allowed: []NewMessage{voiceNote("", "", 4000, "v1")},
			refused: voiceNote("", "", 2000, "v2"),
			want:    ErrVoiceLimit,
			other:   textMessage("", "", "t1"),
		},
		{
			name:    "text messages, by their number",
			limits:  Limits{VoiceMS: 60_000, Texts: 2},
			allowed: []NewMessage{textMessage("", "", "t1"), textMessage("", "", "t2")},
			refused: textMessage("", "", "t3"),
			want:    ErrTextLimit,
			other:   voiceNote("", "", 2000, "v1"),
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			w := newLimitedWorld(t, tc.limits)
			ctx := context.Background()
			ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
			room := w.open(t, ada, rosa)
			with := func(m NewMessage) NewMessage {
				m.RoomID, m.SenderID = room, ada
				return m
			}

			for _, m := range tc.allowed {
				if _, _, err := w.rooms.AddMessage(ctx, with(m)); err != nil {
					t.Fatalf("sending %s: %v", m.IdempotencyKey, err)
				}
			}
			if _, _, err := w.rooms.AddMessage(ctx, with(tc.refused)); !errors.Is(err, tc.want) {
				t.Fatalf("past the limit: err = %v, want %v", err, tc.want)
			}
			// Nothing of the refused message is kept, nor any work to deliver it.
			var kept int
			if err := w.db.QueryRow(ctx, `SELECT count(*) FROM messages WHERE idempotency_key = $1`, tc.refused.IdempotencyKey).Scan(&kept); err != nil {
				t.Fatal(err)
			}
			if kept != 0 {
				t.Errorf("the refused message was kept")
			}
			if _, _, err := w.rooms.AddMessage(ctx, with(tc.other)); err != nil {
				t.Errorf("the other kind, after the refusal: %v", err)
			}
			// The limit is the sender's own: the other person can still send.
			theirs := tc.refused
			theirs.RoomID, theirs.SenderID, theirs.Lang = room, rosa, "es"
			if _, _, err := w.rooms.AddMessage(ctx, theirs); err != nil {
				t.Errorf("someone else sending: %v", err)
			}
		})
	}
}

func TestAResendPastTheLimitGetsTheKeptMessage(t *testing.T) {
	w := newLimitedWorld(t, Limits{VoiceMS: 60_000, Texts: 1})
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)

	first, created, err := w.rooms.AddMessage(ctx, textMessage(room, ada, "t1"))
	if err != nil || !created {
		t.Fatalf("first send: created = %v, err = %v", created, err)
	}
	again, created, err := w.rooms.AddMessage(ctx, textMessage(room, ada, "t1"))
	if err != nil || created || again.ID != first.ID {
		t.Errorf("resend at the limit: %q, created = %v, err = %v; want %q", again.ID, created, err, first.ID)
	}
}

func TestMessagesOlderThanADayDoNotCount(t *testing.T) {
	w := newLimitedWorld(t, Limits{VoiceMS: 5000, Texts: 1})
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)

	for _, m := range []NewMessage{voiceNote(room, ada, 5000, "v1"), textMessage(room, ada, "t1")} {
		if _, _, err := w.rooms.AddMessage(ctx, m); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := w.db.Exec(ctx, `UPDATE messages SET created_at = now() - interval '25 hours'`); err != nil {
		t.Fatal(err)
	}
	for _, m := range []NewMessage{voiceNote(room, ada, 5000, "v2"), textMessage(room, ada, "t2")} {
		if _, _, err := w.rooms.AddMessage(ctx, m); err != nil {
			t.Errorf("a day later, %s: %v", m.IdempotencyKey, err)
		}
	}
}

func TestMessagesSentAtOnceStayWithinTheLimit(t *testing.T) {
	const limit = 3
	w := newLimitedWorld(t, Limits{VoiceMS: 60_000, Texts: limit})
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)

	var (
		wg       sync.WaitGroup
		mu       sync.Mutex
		accepted int
	)
	for i := range 8 {
		wg.Go(func() {
			_, _, err := w.rooms.AddMessage(ctx, textMessage(room, ada, fmt.Sprintf("t%d", i)))
			switch {
			case err == nil:
				mu.Lock()
				accepted++
				mu.Unlock()
			case !errors.Is(err, ErrTextLimit):
				t.Errorf("send %d: %v", i, err)
			}
		})
	}
	wg.Wait()
	if accepted != limit {
		t.Errorf("%d of 8 sent at once were accepted, want %d", accepted, limit)
	}
}

func TestTheTrialsCapIsCountedFromItsStart(t *testing.T) {
	w := newLimitedWorld(t, Limits{VoiceMS: 60_000, Texts: 100})
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)

	// Sent before the trial began (on TestFlight, say): not counted.
	before := voiceNote(room, ada, 4000, "old")
	if _, _, err := w.rooms.AddMessage(ctx, before); err != nil {
		t.Fatal(err)
	}
	var since time.Time
	if err := w.db.QueryRow(ctx, `SELECT now()`).Scan(&since); err != nil {
		t.Fatal(err)
	}
	trial := trialOf(ada, since, Limits{VoiceMS: 5000, Texts: 1})

	send := func(m NewMessage) error {
		m.RoomID, m.SenderID, m.Allowance = room, ada, trial
		_, _, err := w.rooms.AddMessage(ctx, m)
		return err
	}
	for _, step := range []struct {
		m    NewMessage
		want error
	}{
		{voiceNote("", "", 4000, "v1"), nil},
		{voiceNote("", "", 2000, "v2"), ErrTrialLimit},
		{voiceNote("", "", 1000, "v3"), nil}, // the 5 seconds are not used up
		{textMessage("", "", "t1"), nil},
		{textMessage("", "", "t2"), ErrTrialLimit},
	} {
		if err := send(step.m); !errors.Is(err, step.want) {
			t.Errorf("%s: err = %v, want %v", step.m.IdempotencyKey, err, step.want)
		}
	}

	usage, err := w.rooms.Usage(ctx, ada, trial)
	want := Used{Use: allowance.Use{VoiceMS: 5000, Texts: 1}, Limit: Limits{VoiceMS: 5000, Texts: 1}}
	if err != nil || usage.Day != nil || usage.Period == nil || *usage.Period != want {
		t.Errorf("Usage = %+v (%v); want %+v, without the note before the trial", usage, err, want)
	}
	// Without the trial, the daily limit applies again: more is allowed.
	if _, _, err := w.rooms.AddMessage(ctx, textMessage(room, ada, "t3")); err != nil {
		t.Errorf("after the trial: %v", err)
	}
}

// In the trial, the interpreter's speech in the person's voice counts with
// their voice notes (ADR 0034, addendum); without a subscription to count
// against, the daily limits count notes alone.
func TestTheInterpretersSpeechCountsInAnAllowanceOnly(t *testing.T) {
	w := newLimitedWorld(t, Limits{VoiceMS: 5000, Texts: 100})
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)
	var since time.Time
	if err := w.db.QueryRow(ctx, `SELECT now() - interval '1 second'`).Scan(&since); err != nil {
		t.Fatal(err)
	}
	trial := trialOf(ada, since, Limits{VoiceMS: 5000, Texts: 50})

	// Three seconds of the interpreter's speech, made.
	if _, err := w.db.Exec(ctx, `INSERT INTO interpreter_speech (user_id, speech_ms, created_at) VALUES ($1, 3000, now())`, ada); err != nil {
		t.Fatal(err)
	}
	inTrial := func(m NewMessage) NewMessage {
		m.RoomID, m.SenderID, m.Allowance = room, ada, trial
		return m
	}
	if _, _, err := w.rooms.AddMessage(ctx, inTrial(voiceNote("", "", 2500, "v1"))); !errors.Is(err, ErrTrialLimit) {
		t.Errorf("a note past what the interpreter left: err = %v, want ErrTrialLimit", err)
	}
	if _, _, err := w.rooms.AddMessage(ctx, inTrial(voiceNote("", "", 2000, "v2"))); err != nil {
		t.Errorf("a note within it: %v", err)
	}
	usage, err := w.rooms.Usage(ctx, ada, trial)
	if want := (Used{Use: allowance.Use{VoiceMS: 5000}, Limit: Limits{VoiceMS: 5000, Texts: 50}}); err != nil || usage.Period == nil || *usage.Period != want {
		t.Errorf("Usage in the trial = %+v (%v), want %+v", usage, err, want)
	}

	// Out of the trial, only the 2 seconds of notes count against the day's 5.
	if _, _, err := w.rooms.AddMessage(ctx, voiceNote(room, ada, 3000, "v3")); err != nil {
		t.Errorf("a note within the daily limit: %v", err)
	}
	usage, err = w.rooms.Usage(ctx, ada, nil)
	if want := (Used{Use: allowance.Use{VoiceMS: 5000}, Limit: Limits{VoiceMS: 5000, Texts: 100}}); err != nil || usage.Period != nil || *usage.Day != want {
		t.Errorf("Usage over the day = %+v (%v), want %+v", usage, err, want)
	}
}

// A subscriber's month and day are counted together (ADR 0041): voice notes
// and the interpreter's speech, stopped by whichever runs out first.
func TestASubscribersMonthAndDay(t *testing.T) {
	w := newLimitedWorld(t, Limits{VoiceMS: 1, Texts: 1}) // the server's own limits do not hold for them
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)
	began := time.Now().Add(-10 * 24 * time.Hour)
	month := func(since time.Time) *allowance.Allowance {
		return &allowance.Allowance{
			UserID: ada, Payer: ada, Since: since,
			Period: Limits{VoiceMS: 10_000, Texts: 3}, Day: Limits{VoiceMS: 4000, Texts: 2},
			Shares: []allowance.Share{{UserID: ada, From: since}},
		}
	}
	send := func(m NewMessage, a *allowance.Allowance) error {
		m.RoomID, m.SenderID, m.Allowance = room, ada, a
		_, _, err := w.rooms.AddMessage(ctx, m)
		return err
	}
	// Earlier this month: 5 seconds of the interpreter, and a text.
	if _, err := w.db.Exec(ctx, `INSERT INTO interpreter_speech (user_id, speech_ms, created_at) VALUES ($1, 5000, now() - interval '3 days')`, ada); err != nil {
		t.Fatal(err)
	}
	if err := send(textMessage("", "", "t0"), month(began)); err != nil {
		t.Fatal(err)
	}
	if _, err := w.db.Exec(ctx, `UPDATE messages SET created_at = now() - interval '3 days'`); err != nil {
		t.Fatal(err)
	}

	for _, step := range []struct {
		m    NewMessage
		want error
	}{
		{voiceNote("", "", 3000, "v1"), nil},
		{voiceNote("", "", 1500, "v2"), ErrVoiceLimit}, // 4.5 of the day's 4 seconds
		{voiceNote("", "", 3000, "v3"), ErrMonthLimit}, // past both: the month is what to say
		{textMessage("", "", "t1"), nil},
		{textMessage("", "", "t2"), nil},
		{textMessage("", "", "t3"), ErrMonthLimit},
	} {
		if err := send(step.m, month(began)); !errors.Is(err, step.want) {
			t.Errorf("%s: err = %v, want %v", step.m.IdempotencyKey, err, step.want)
		}
	}
	usage, err := w.rooms.Usage(ctx, ada, month(began))
	if err != nil || usage.Period == nil || usage.Day == nil {
		t.Fatalf("Usage = %+v, %v", usage, err)
	}
	if usage.Period.Use != (allowance.Use{VoiceMS: 8000, Texts: 3}) || usage.Day.Use != (allowance.Use{VoiceMS: 3000, Texts: 2}) {
		t.Errorf("used %+v of the month and %+v of the day", usage.Period.Use, usage.Day.Use)
	}

	// The subscription renews: the month starts fresh, and the day with it.
	renewed := time.Now().Add(time.Second)
	usage, err = w.rooms.Usage(ctx, ada, month(renewed))
	if err != nil || usage.Period.Use != (allowance.Use{}) || usage.Day.Use != (allowance.Use{}) {
		t.Errorf("after renewing: %+v, %+v (%v); want nothing used", usage.Period, usage.Day, err)
	}
}

func TestNotesSentAtOnceStayWithinTheMonth(t *testing.T) {
	w := newLimitedWorld(t, Limits{})
	ctx := context.Background()
	ada, rosa := w.user(t, "ada", "en"), w.user(t, "rosa", "es")
	room := w.open(t, ada, rosa)
	since := time.Now().Add(-time.Hour)
	month := &allowance.Allowance{
		UserID: ada, Payer: ada, Since: since, Period: Limits{VoiceMS: 3000},
		Shares: []allowance.Share{{UserID: ada, From: since}},
	}
	var wg sync.WaitGroup
	for i := range 8 {
		wg.Go(func() {
			m := voiceNote(room, ada, 1000, fmt.Sprintf("v%d", i))
			m.Allowance = month
			if _, _, err := w.rooms.AddMessage(ctx, m); err != nil && !errors.Is(err, ErrMonthLimit) {
				t.Errorf("send %d: %v", i, err)
			}
		})
	}
	wg.Wait()
	if usage, err := w.rooms.Usage(ctx, ada, month); err != nil || usage.Period.VoiceMS != 3000 {
		t.Errorf("used %+v (%v), want exactly the 3 seconds", usage.Period, err)
	}
}
