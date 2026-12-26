// Package budget keeps what the server spends on each paid engine within a
// monthly budget (ADR 0039). The wrappers in engines.go count what is about
// to be sent, before it is sent, and past the budget they refuse without
// calling the engine.
package budget

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/PelumiWeb/translator-app-go/server/internal/provider"
)

// warnAt is how much of a budget is spent when the owner is first told.
const warnAt = 0.8

// Engine is a paid service, what it charges, and what may be spent on it in
// a calendar month (UTC).
type Engine struct {
	Name     string  // as it is recorded: "fish"
	Label    string  // as the owner is told: "Fish Audio"
	Unit     string  // what it charges by: "bytes"
	PriceUSD float64 // for one unit
	LimitUSD float64
}

// limit is the budget in units, rounded down.
func (e Engine) limit() int64 {
	return int64(e.LimitUSD / e.PriceUSD)
}

// Notices tells the owner something, in the caller's transaction.
type Notices interface {
	EnqueueOwnerNotice(ctx context.Context, tx pgx.Tx, text string) error
}

type Store struct {
	db      *pgxpool.Pool
	notices Notices
}

func NewStore(db *pgxpool.Pool, notices Notices) *Store {
	return &Store{db: db, notices: notices}
}

// Spend counts units about to be sent to the engine, or returns
// provider.ErrBudgetSpent, counting nothing, when they do not fit in what is
// left of the month's budget. The owner is told once at 80%, and once when
// something is first refused.
//
// Units are counted before the call and not given back if it fails: after a
// timeout there is no telling whether the engine charged. The count can so be
// a little above the bill, never below it.
func (s *Store) Spend(ctx context.Context, e Engine, units int64) error {
	limit := e.limit()
	refused := false
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		// The row exists before the check, so that two workers' first calls
		// of a month take turns on it like any others.
		if _, err := tx.Exec(ctx, `
			INSERT INTO engine_use (engine, month, units)
			VALUES ($1, date_trunc('month', now() AT TIME ZONE 'UTC')::date, 0)
			ON CONFLICT DO NOTHING`, e.Name); err != nil {
			return err
		}
		var used int64
		err := tx.QueryRow(ctx, `
			UPDATE engine_use SET units = units + $2
			WHERE engine = $1 AND month = date_trunc('month', now() AT TIME ZONE 'UTC')::date
			  AND units + $2 <= $3
			RETURNING units`, e.Name, units, limit).Scan(&used)
		if errors.Is(err, pgx.ErrNoRows) {
			// Not returned as an error here: the transaction has to commit
			// for the owner to be told.
			refused = true
			return s.tellRefused(ctx, tx, e, limit)
		}
		if err != nil {
			return err
		}
		mark := int64(warnAt * float64(limit))
		if used >= mark && used-units < mark {
			return s.notices.EnqueueOwnerNotice(ctx, tx, fmt.Sprintf(
				"%s has used 80%% of this month's $%.2f.", e.Label, e.LimitUSD))
		}
		return nil
	})
	if err != nil {
		return fmt.Errorf("counting against the %s budget: %w", e.Name, err)
	}
	if refused {
		return provider.ErrBudgetSpent
	}
	return nil
}

func (s *Store) tellRefused(ctx context.Context, tx pgx.Tx, e Engine, limit int64) error {
	tag, err := tx.Exec(ctx, `
		UPDATE engine_use SET told_limit = $2
		WHERE engine = $1 AND month = date_trunc('month', now() AT TIME ZONE 'UTC')::date
		  AND told_limit IS DISTINCT FROM $2`, e.Name, limit)
	if err != nil || tag.RowsAffected() == 0 {
		return err
	}
	return s.notices.EnqueueOwnerNotice(ctx, tx, fmt.Sprintf(
		"%s has used up this month's $%.2f and is paused. Raise its budget to go on.", e.Label, e.LimitUSD))
}

// Use is what was sent to one engine in one month.
type Use struct {
	Engine string
	Month  time.Time
	Units  int64
}

// Recent lists what was sent to each engine this month and in the two before
// it, newest first.
func (s *Store) Recent(ctx context.Context) ([]Use, error) {
	rows, err := s.db.Query(ctx, `
		SELECT engine, month, units FROM engine_use
		WHERE month > (now() AT TIME ZONE 'UTC')::date - interval '3 months'
		ORDER BY month DESC, engine`)
	if err != nil {
		return nil, fmt.Errorf("reading what the engines were sent: %w", err)
	}
	uses, err := pgx.CollectRows(rows, pgx.RowToStructByPos[Use])
	if err != nil {
		return nil, fmt.Errorf("reading what the engines were sent: %w", err)
	}
	return uses, nil
}
