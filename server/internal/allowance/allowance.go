// Package allowance counts what a person has sent against what they may: over
// their free trial or their month, and over the last 24 hours (ADR 0041).
// Voice notes are added in one package and the interpreter's speech in
// another; both count here, so the two cannot disagree.
package allowance

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
)

var (
	// ErrTrial means the free trial's cap is used up; ErrMonth, the
	// subscription's month; ErrDay, the last 24 hours.
	ErrTrial = errors.New("allowance: the free trial's cap is used up")
	ErrMonth = errors.New("allowance: the month's allowance is used up")
	ErrDay   = errors.New("allowance: the day's limit is used up")
)

// Limits is an amount of a person's voice and of their text messages. A zero
// field means no limit of that kind.
type Limits struct {
	VoiceMS int // voice notes, and the interpreter's speech in their voice
	Texts   int // text messages, by their number
}

// Share is one person's use, over the time it counts.
type Share struct {
	UserID string
	From   time.Time
	Until  time.Time // zero while it still counts
}

// Allowance is what one person may send.
type Allowance struct {
	// UserID is the person. The day's limit is theirs alone.
	UserID string
	// Payer is whose subscription it is. Holding their row makes everyone who
	// draws on it take turns.
	Payer string
	// Trial says that Period is the free trial's cap, not a month.
	Trial bool
	// Period is the amount for the whole trial or month, and Shares whose use
	// counts against it.
	Period Limits
	Shares []Share
	// Day is the amount for any 24 hours, counted from Since at the earliest,
	// so that a trial used up on its last day does not hold back the first
	// day paid for.
	Day   Limits
	Since time.Time
}

// Use is how much was sent.
type Use struct {
	VoiceMS int
	Texts   int
}

// Querier is what reading needs: a pool or a transaction.
type Querier interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

// Lock makes the caller's transaction take its turn with every other request
// that draws on the same allowance, so that two sent at once cannot both slip
// under it. Call it before adding what is to be counted.
func (a Allowance) Lock(ctx context.Context, tx pgx.Tx) error {
	_, err := tx.Exec(ctx, `SELECT 1 FROM users WHERE id = $1 FOR UPDATE`, a.Payer)
	return err
}

// Used adds up the period's use and the day's. voice_use (migration 0015) is
// what counts as a person's voice: their voice notes, and the interpreter's
// speech, made or being made.
func (a Allowance) Used(ctx context.Context, q Querier) (period, day Use, err error) {
	users := make([]string, len(a.Shares))
	from := make([]time.Time, len(a.Shares))
	until := make([]*time.Time, len(a.Shares)) // nil, so NULL, for one that still counts
	for i, s := range a.Shares {
		users[i], from[i] = s.UserID, s.From
		if !s.Until.IsZero() {
			until[i] = &s.Until
		}
	}
	err = q.QueryRow(ctx, `
		WITH shares AS (
			SELECT * FROM unnest($1::uuid[], $2::timestamptz[], $3::timestamptz[]) AS s (user_id, from_at, until_at)
		)
		SELECT
			(SELECT coalesce(sum(v.ms), 0) FROM shares s JOIN voice_use v
				ON v.user_id = s.user_id AND v.created_at >= s.from_at AND (s.until_at IS NULL OR v.created_at < s.until_at)),
			(SELECT count(*) FROM shares s JOIN messages m
				ON m.sender_id = s.user_id AND m.kind = 'text' AND m.created_at >= s.from_at AND (s.until_at IS NULL OR m.created_at < s.until_at)),
			(SELECT coalesce(sum(ms), 0) FROM voice_use
				WHERE user_id = $4 AND created_at > greatest(now() - interval '24 hours', $5)),
			(SELECT count(*) FROM messages
				WHERE sender_id = $4 AND kind = 'text' AND created_at > greatest(now() - interval '24 hours', $5))`,
		users, from, until, a.UserID, a.Since,
	).Scan(&period.VoiceMS, &period.Texts, &day.VoiceMS, &day.Texts)
	if err != nil {
		return Use{}, Use{}, fmt.Errorf("adding up what was used: %w", err)
	}
	return period, day, nil
}

// CheckVoice returns ErrTrial, ErrMonth or ErrDay when the voice used, and
// extraMS more, is past the allowance. A voice note is checked once it is
// added, with 0 more. Speech is let through whole while anything is left, and
// checked before it is added, with 1 more.
func (a Allowance) CheckVoice(ctx context.Context, q Querier, extraMS int) error {
	period, day, err := a.Used(ctx, q)
	if err != nil {
		return err
	}
	return a.check(period.VoiceMS+extraMS, a.Period.VoiceMS, day.VoiceMS+extraMS, a.Day.VoiceMS)
}

// CheckTexts is CheckVoice for text messages, with the new one added.
func (a Allowance) CheckTexts(ctx context.Context, q Querier) error {
	period, day, err := a.Used(ctx, q)
	if err != nil {
		return err
	}
	return a.check(period.Texts, a.Period.Texts, day.Texts, a.Day.Texts)
}

// check names the longer wait first: someone past both is told of the month,
// since more tomorrow would not be true.
func (a Allowance) check(period, periodLimit, day, dayLimit int) error {
	switch {
	case periodLimit > 0 && period > periodLimit && a.Trial:
		return ErrTrial
	case periodLimit > 0 && period > periodLimit:
		return ErrMonth
	case dayLimit > 0 && day > dayLimit:
		return ErrDay
	}
	return nil
}
