package budget

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/PelumiWeb/translator-app-go/server/internal/provider"
)

// translationWait is how long a message waits before asking again whether
// there is budget to translate it: the owner may have raised it, or a new
// month begun.
const translationWait = 15 * time.Minute

// Spender counts what is about to be sent: Store, or a fake in tests.
type Spender interface {
	Spend(ctx context.Context, e Engine, units int64) error
}

// Translator refuses, past the budget, in a way that makes the message wait:
// without its translation there is nothing to deliver.
type Translator struct {
	provider.Translator
	Budget Spender
	Engine Engine
}

func (t Translator) Translate(ctx context.Context, text, from, to string) (string, error) {
	err := t.Budget.Spend(ctx, t.Engine, int64(utf8.RuneCountInString(text)))
	if errors.Is(err, provider.ErrBudgetSpent) {
		return "", provider.Postpone(err, translationWait)
	}
	if err != nil {
		return "", err
	}
	return t.Translator.Translate(ctx, text, from, to)
}

// Synthesizer refuses for good past the budget: the phones then speak in
// their own voices, as they do whenever the engine fails.
type Synthesizer struct {
	provider.Synthesizer
	Budget Spender
	Engine Engine
}

func (s Synthesizer) Synthesize(ctx context.Context, voice io.Reader, opts provider.SynthesisOptions, out io.Writer) error {
	// Fish Audio charges by the UTF-8 byte, which is what len counts.
	if err := spendOrFail(ctx, s.Budget, s.Engine, int64(len(strings.TrimSpace(opts.Text)))); err != nil {
		return err
	}
	return s.Synthesizer.Synthesize(ctx, voice, opts, out)
}

// Transcriber refuses for good past the budget: someone is holding the phone,
// waiting for the words.
type Transcriber struct {
	provider.Provider
	Budget Spender
	Engine Engine
}

const (
	// The phones record 16 kHz, 16-bit mono.
	bytesPerSecond = 32_000
	// Groq charges a shorter recording as this long.
	minSeconds = 10
)

func (t Transcriber) Transcribe(ctx context.Context, audio io.Reader, opts provider.Options, onPartial func(string)) (provider.Result, error) {
	// Read whole to know its length. It is at most a few megabytes, and the
	// engine's request holds it in memory anyway.
	recording, err := io.ReadAll(audio)
	if err != nil {
		return provider.Result{}, fmt.Errorf("reading audio: %w", err)
	}
	seconds := (len(recording) + bytesPerSecond - 1) / bytesPerSecond // rounded up
	if err := spendOrFail(ctx, t.Budget, t.Engine, int64(max(seconds, minSeconds))); err != nil {
		return provider.Result{}, err
	}
	return t.Provider.Transcribe(ctx, bytes.NewReader(recording), opts, onPartial)
}

func spendOrFail(ctx context.Context, budget Spender, e Engine, units int64) error {
	err := budget.Spend(ctx, e, units)
	if errors.Is(err, provider.ErrBudgetSpent) {
		return provider.Permanent(err)
	}
	return err
}
