package budget

import (
	"bytes"
	"context"
	"errors"
	"io"
	"strings"
	"sync"
	"testing"

	"github.com/jackc/pgx/v5"

	"github.com/PelumiWeb/translator-app-go/server/internal/provider"
	"github.com/PelumiWeb/translator-app-go/server/internal/testdb"
)

// told records what the owner is told.
type told struct {
	mu    sync.Mutex
	texts []string
}

func (o *told) EnqueueOwnerNotice(_ context.Context, _ pgx.Tx, text string) error {
	o.mu.Lock()
	defer o.mu.Unlock()
	o.texts = append(o.texts, text)
	return nil
}

// A dollar a unit, so limits read as units.
func engine(limit float64) Engine {
	return Engine{Name: "fish", Label: "Fish Audio", Unit: "bytes", PriceUSD: 1, LimitUSD: limit}
}

func TestSpendStopsAtTheLimitAndTellsTheOwnerOnce(t *testing.T) {
	owner := &told{}
	db := testdb.New(t)
	store := NewStore(db, owner)
	ctx := context.Background()

	steps := []struct {
		name    string
		limit   float64
		units   int64
		refused bool
		told    int // in all, so far
	}{
		{"well within", 100, 79, false, 0},
		{"reaching 80%", 100, 1, false, 1},
		{"more, not told again", 100, 10, false, 1},
		{"more than is left", 100, 11, true, 2},
		{"refused again, not told again", 100, 11, true, 2},
		{"what still fits goes through", 100, 10, false, 2},
		{"a raised budget lets more through", 200, 50, false, 2},
		{"80% of the raised budget", 200, 10, false, 3},
		{"past the raised budget", 200, 50, true, 4},
	}
	for _, s := range steps {
		err := store.Spend(ctx, engine(s.limit), s.units)
		if got := errors.Is(err, provider.ErrBudgetSpent); got != s.refused || (err != nil && !got) {
			t.Fatalf("%s: err = %v, want refused = %v", s.name, err, s.refused)
		}
		if len(owner.texts) != s.told {
			t.Fatalf("%s: the owner was told %q, want %d", s.name, owner.texts, s.told)
		}
	}
	if want := "Fish Audio has used 80% of this month's $100.00."; owner.texts[0] != want {
		t.Errorf("told %q, want %q", owner.texts[0], want)
	}

	// Another engine has a budget of its own, and a new month starts again.
	other := engine(100)
	other.Name = "azure"
	if err := store.Spend(ctx, other, 50); err != nil {
		t.Errorf("another engine: %v", err)
	}
	if _, err := db.Exec(ctx, `UPDATE engine_use SET month = month - interval '1 month' WHERE engine = 'fish'`); err != nil {
		t.Fatal(err)
	}
	if err := store.Spend(ctx, engine(100), 5); err != nil {
		t.Errorf("a new month: %v", err)
	}
	uses, err := store.Recent(ctx)
	if err != nil || len(uses) != 3 || uses[1].Units != 5 || uses[2].Units != 160 {
		t.Errorf("Recent = %+v, %v; want azure and 5 this month, 160 the last", uses, err)
	}
}

func TestSpendAtOnceNeverPassesTheLimit(t *testing.T) {
	store := NewStore(testdb.New(t), &told{})
	var wg sync.WaitGroup
	var mu sync.Mutex
	through := 0
	for range 20 {
		wg.Go(func() {
			err := store.Spend(context.Background(), engine(10), 1)
			if err != nil && !errors.Is(err, provider.ErrBudgetSpent) {
				t.Error(err)
			}
			if err == nil {
				mu.Lock()
				through++
				mu.Unlock()
			}
		})
	}
	wg.Wait()
	if through != 10 {
		t.Errorf("%d went through, want 10", through)
	}
}

// spender records what is counted, and answers with err.
type spender struct {
	units int64
	err   error
}

func (s *spender) Spend(_ context.Context, _ Engine, units int64) error {
	s.units = units
	return s.err
}

// called is every engine at once, recording that it was called and what it heard.
type called struct {
	n     int
	audio []byte
}

func (c *called) Translate(context.Context, string, string, string) (string, error) {
	c.n++
	return "hola", nil
}

func (c *called) Synthesize(context.Context, io.Reader, provider.SynthesisOptions, io.Writer) error {
	c.n++
	return nil
}

func (c *called) Transcribe(_ context.Context, audio io.Reader, _ provider.Options, _ func(string)) (provider.Result, error) {
	c.n++
	c.audio, _ = io.ReadAll(audio)
	return provider.Result{}, nil
}

func TestEnginesCountWhatTheyChargeFor(t *testing.T) {
	ctx := context.Background()
	clip := bytes.Repeat([]byte{7}, 12*bytesPerSecond+1)
	tests := []struct {
		name      string
		call      func(*called, *spender) error
		units     int64
		postponed bool // past the budget; otherwise it fails for good
	}{
		{"translation, by the character", func(c *called, s *spender) error {
			_, err := Translator{Translator: c, Budget: s}.Translate(ctx, "ẹ káàárọ̀", "yo", "es")
			return err
		}, 9, true},
		{"speech, by the byte", func(c *called, s *spender) error {
			return Synthesizer{Synthesizer: c, Budget: s}.Synthesize(ctx, nil, provider.SynthesisOptions{Text: " ñandú "}, nil)
		}, 7, false},
		{"transcription, by the second", func(c *called, s *spender) error {
			_, err := Transcriber{Provider: c, Budget: s}.Transcribe(ctx, bytes.NewReader(clip), provider.Options{}, nil)
			return err
		}, 13, false},
		{"a short recording, as ten seconds", func(c *called, s *spender) error {
			_, err := Transcriber{Provider: c, Budget: s}.Transcribe(ctx, strings.NewReader("RIFF"), provider.Options{}, nil)
			return err
		}, 10, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			c, s := &called{}, &spender{}
			if err := tt.call(c, s); err != nil || c.n != 1 || s.units != tt.units {
				t.Errorf("err = %v, called %d times, counted %d; want once and %d", err, c.n, s.units, tt.units)
			}

			c, s = &called{}, &spender{err: provider.ErrBudgetSpent}
			err := tt.call(c, s)
			if c.n != 0 {
				t.Error("the engine was called past its budget")
			}
			if !errors.Is(err, provider.ErrBudgetSpent) {
				t.Errorf("err = %v, want ErrBudgetSpent", err)
			}
			if _, postponed := provider.PostponedFor(err); postponed != tt.postponed || provider.IsPermanent(err) == tt.postponed {
				t.Errorf("postponed = %v, permanent = %v", postponed, provider.IsPermanent(err))
			}

			// A database in trouble is worth retrying, and never lets a call through uncounted.
			c, s = &called{}, &spender{err: errors.New("no database")}
			if err := tt.call(c, s); err == nil || provider.IsPermanent(err) || c.n != 0 {
				t.Errorf("uncounted: err = %v, called %d times", err, c.n)
			}
		})
	}

	c := &called{}
	if _, err := (Transcriber{Provider: c, Budget: &spender{}}).Transcribe(ctx, bytes.NewReader(clip), provider.Options{}, nil); err != nil || !bytes.Equal(c.audio, clip) {
		t.Errorf("the engine heard %d bytes of %d (%v)", len(c.audio), len(clip), err)
	}
}
