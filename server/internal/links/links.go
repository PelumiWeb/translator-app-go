// Package links keeps listening links (ADR 0042): what a person said,
// translated and in their own voice, for anyone who has the link to hear in a
// browser, until it expires or they stop it.
package links

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const (
	// Lifetime is how long a link works (the owner's choice, 2026-12-29).
	Lifetime = 7 * 24 * time.Hour
	// MaxPerDay is how many links one person may make in any 24 hours. Each
	// keeps a copy of its audio for a week.
	MaxPerDay = 20
)

var (
	// ErrNoLink is the answer for a link that never was, has expired or was
	// stopped, and for one whose sender is suspended: whoever opens it cannot
	// tell which.
	ErrNoLink = errors.New("links: no such link")
	// ErrLimit means the person has made as many links as one day allows.
	ErrLimit = errors.New("links: too many links today")
)

// Link is a link as its sender sees it.
type Link struct {
	ID        string
	Lang      string
	Text      string
	CreatedAt time.Time
	ExpiresAt time.Time
}

// Heard is a link as whoever opens it sees it.
type Heard struct {
	Link
	SenderID     string
	SenderName   string
	SenderHandle string
	AudioKey     string
}

// New is a link to make: AudioKey is a copy of the speech that is the link's
// own.
type New struct {
	SenderID string
	Lang     string
	Text     string
	AudioKey string
}

// Store keeps links in Postgres.
type Store struct {
	db *pgxpool.Pool
}

func NewStore(db *pgxpool.Pool) *Store { return &Store{db: db} }

// Create makes a link and returns it with its token, which is not kept: only
// its hash is, so no one who reads the database can open a link.
func (s *Store) Create(ctx context.Context, n New) (link Link, token string, err error) {
	raw := make([]byte, 24) // 192 bits: past guessing, and short enough for a link
	if _, err := rand.Read(raw); err != nil {
		return Link{}, "", fmt.Errorf("making a link's token: %w", err)
	}
	token = base64.RawURLEncoding.EncodeToString(raw)

	link = Link{Lang: n.Lang, Text: n.Text}
	err = pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		// Links made at once take turns, as messages do, so that the day's
		// limit holds.
		if _, err := tx.Exec(ctx, `SELECT 1 FROM users WHERE id = $1 FOR UPDATE`, n.SenderID); err != nil {
			return err
		}
		var today int
		if err := tx.QueryRow(ctx,
			`SELECT count(*) FROM listening_links WHERE sender_id = $1 AND created_at > now() - interval '24 hours'`, n.SenderID,
		).Scan(&today); err != nil {
			return err
		}
		if today >= MaxPerDay {
			return ErrLimit
		}
		return tx.QueryRow(ctx, `
			INSERT INTO listening_links (token_hash, sender_id, lang, text, audio_key, expires_at)
			VALUES ($1, $2, $3, $4, $5, now() + $6::interval)
			RETURNING id, created_at, expires_at`,
			hash(token), n.SenderID, n.Lang, n.Text, n.AudioKey, Lifetime,
		).Scan(&link.ID, &link.CreatedAt, &link.ExpiresAt)
	})
	if errors.Is(err, ErrLimit) {
		return Link{}, "", err
	}
	if err != nil {
		return Link{}, "", fmt.Errorf("making a link: %w", err)
	}
	return link, token, nil
}

// Working lists the person's links that still work, the newest first.
func (s *Store) Working(ctx context.Context, senderID string) ([]Link, error) {
	rows, err := s.db.Query(ctx, `
		SELECT id, lang, text, created_at, expires_at FROM listening_links
		WHERE sender_id = $1 AND revoked_at IS NULL AND expires_at > now()
		ORDER BY created_at DESC, id`, senderID)
	if err != nil {
		return nil, fmt.Errorf("listing links: %w", err)
	}
	found, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (Link, error) {
		var l Link
		err := row.Scan(&l.ID, &l.Lang, &l.Text, &l.CreatedAt, &l.ExpiresAt)
		return l, err
	})
	if err != nil {
		return nil, fmt.Errorf("listing links: %w", err)
	}
	return found, nil
}

// Open finds the link a token opens.
func (s *Store) Open(ctx context.Context, token string) (Heard, error) {
	var h Heard
	err := s.db.QueryRow(ctx, `
		SELECT l.id, l.lang, l.text, l.created_at, l.expires_at, l.audio_key, u.id, u.display_name, coalesce(u.handle, '')
		FROM listening_links l JOIN users u ON u.id = l.sender_id
		WHERE l.token_hash = $1 AND l.revoked_at IS NULL AND l.expires_at > now() AND u.suspended_at IS NULL`, hash(token),
	).Scan(&h.ID, &h.Lang, &h.Text, &h.CreatedAt, &h.ExpiresAt, &h.AudioKey, &h.SenderID, &h.SenderName, &h.SenderHandle)
	if errors.Is(err, pgx.ErrNoRows) {
		return Heard{}, ErrNoLink
	}
	if err != nil {
		return Heard{}, fmt.Errorf("opening a link: %w", err)
	}
	return h, nil
}

// Stop ends one of the person's links at once, clears its words, and returns
// its audio for the caller to delete.
func (s *Store) Stop(ctx context.Context, senderID, linkID string) (audioKey string, err error) {
	keys, err := s.stop(ctx, `sender_id = $1 AND id = $2`, senderID, linkID)
	if err != nil {
		return "", err
	}
	if len(keys) == 0 {
		return "", ErrNoLink
	}
	return keys[0], nil
}

// StopAll ends every link of the person's, and returns their audio for the
// caller to delete: before their account goes, or the voice they speak in.
func (s *Store) StopAll(ctx context.Context, senderID string) (audioKeys []string, err error) {
	return s.stop(ctx, `sender_id = $1`, senderID)
}

func (s *Store) stop(ctx context.Context, which string, args ...any) ([]string, error) {
	// The subquery reads the rows as they were, so the keys can be returned
	// by the statement that clears them.
	rows, err := s.db.Query(ctx, `
		UPDATE listening_links l SET revoked_at = now(), text = '', audio_key = NULL
		FROM (SELECT id, audio_key FROM listening_links WHERE revoked_at IS NULL AND `+which+` FOR UPDATE) prior
		WHERE l.id = prior.id
		RETURNING prior.audio_key`, args...)
	if err != nil {
		return nil, fmt.Errorf("stopping links: %w", err)
	}
	keys, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		return nil, fmt.Errorf("stopping links: %w", err)
	}
	return keys, nil
}

// TakeExpired forgets the links that have expired, and returns the audio of
// those not stopped before, for the caller to delete.
func (s *Store) TakeExpired(ctx context.Context) (audioKeys []string, err error) {
	rows, err := s.db.Query(ctx, `DELETE FROM listening_links WHERE expires_at <= now() RETURNING coalesce(audio_key, '')`)
	if err != nil {
		return nil, fmt.Errorf("forgetting expired links: %w", err)
	}
	all, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		return nil, fmt.Errorf("forgetting expired links: %w", err)
	}
	for _, key := range all {
		if key != "" {
			audioKeys = append(audioKeys, key)
		}
	}
	return audioKeys, nil
}

func hash(token string) []byte {
	sum := sha256.Sum256([]byte(token))
	return sum[:]
}

// Deleter is the store of the links' audio, as the sweep needs it.
type Deleter interface {
	Delete(ctx context.Context, key string) error
}

// Sweep deletes expired links and their audio, now and at every interval,
// until ctx is cancelled. Running it in two processes at once is harmless:
// each row is deleted by one of them.
func (s *Store) Sweep(ctx context.Context, audio Deleter, every time.Duration, logger *slog.Logger) {
	ticker := time.NewTicker(every)
	defer ticker.Stop()
	for {
		keys, err := s.TakeExpired(ctx)
		if err != nil && ctx.Err() == nil {
			logger.Error("sweeping listening links", "error", err)
		}
		for _, key := range keys {
			// The rows are gone, so these files have to go even during shutdown.
			if err := audio.Delete(context.WithoutCancel(ctx), key); err != nil {
				logger.Warn("deleting a link's audio", "error", err)
			}
		}
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}
	}
}
