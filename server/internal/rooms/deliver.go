package rooms

import (
	"bytes"
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/provider"
)

// VoiceKeeper finds the voice a user keeps on the server (ADR 0016).
type VoiceKeeper interface {
	Voice(ctx context.Context, userID string) (accounts.Voice, error)
}

// VoiceFiles opens kept voice recordings.
type VoiceFiles interface {
	Open(ctx context.Context, key string) (io.ReadSeekCloser, error)
}

// MessageFiles stores the audio of messages.
type MessageFiles interface {
	Put(ctx context.Context, key string, r io.Reader) error
	Delete(ctx context.Context, key string) error
}

// Deliverer makes what a message becomes for the listeners of one language:
// the translation, then the translation spoken in the sender's voice; then it
// tells their phones. The queue's workers run it, one job per message and
// language, and retry it. A text message stops at the translation; a second
// job speaks it when someone asks to hear it (Store.RequestSpeech).
type Deliverer struct {
	Store *Store

	// Translator is nil when the server has no translation service; a
	// message then reaches only the listeners of its own language.
	Translator provider.Translator
	// Speaker is nil when the server has no voice engine; the listeners'
	// phones then read the translations aloud.
	Speaker provider.Synthesizer

	Voices   VoiceKeeper
	Files    VoiceFiles   // where kept voices are stored
	Messages MessageFiles // where message audio is stored

	// Pusher is nil when the server has no push service: the listeners
	// then see a message when they next open the app.
	Pusher Pusher
	Phones PhoneBook
	// ReportsTo is the ID (handle) of the owner's account, whose phones are
	// told of each new report, and of budgets running out. Empty for no one.
	ReportsTo string
}

// Deliver translates the message and speaks it. A retry picks up where the
// last attempt stopped: a translation already made is not made again.
func (d *Deliverer) Deliver(ctx context.Context, messageID, lang string, attempt int) error {
	work, err := d.Store.delivery(ctx, messageID, lang)
	if errors.Is(err, ErrNoMessage) {
		// Deleted with its sender's account while the job waited.
		return provider.Permanent(err)
	}
	if err != nil {
		return err
	}
	if work.status == StatusReady {
		return nil // an earlier attempt finished; only marking the job done was lost
	}

	text := work.text
	if text == "" {
		if d.Translator == nil {
			return provider.Permanent(errors.New("this server has no translation service"))
		}
		text, err = d.Translator.Translate(ctx, work.transcript, work.lang, lang)
		if err != nil {
			return err
		}
		if work.kind == KindText {
			// Read, not heard: the words are what the listener waits for.
			return d.Store.wordsReady(ctx, messageID, lang, text)
		}
		if err := d.Store.saveTranslation(ctx, messageID, lang, text); err != nil {
			return err
		}
	}

	if d.Speaker == nil {
		return d.Store.ready(ctx, messageID, lang, VoicePhone, "")
	}
	voice, err := d.Voices.Voice(ctx, work.senderID)
	if errors.Is(err, accounts.ErrNoVoice) {
		// They chose not to keep a voice, or deleted it: the listener's
		// phone reads the words instead.
		return d.Store.ready(ctx, messageID, lang, VoicePhone, "")
	}
	if err != nil {
		return fmt.Errorf("finding the sender's voice: %w", err)
	}
	sample, err := d.Files.Open(ctx, voice.BlobKey)
	if err != nil {
		return fmt.Errorf("opening the sender's voice: %w", err)
	}
	defer sample.Close()

	spoken := speakable(text)
	if spoken == "" {
		// Nothing left to say once the masked words are left out.
		return d.Store.ready(ctx, messageID, lang, VoicePhone, "")
	}
	var speech bytes.Buffer
	opts := provider.SynthesisOptions{Text: spoken, Language: lang, Attempt: attempt, VoiceText: voice.Transcript}
	if err := d.Speaker.Synthesize(ctx, sample, opts, &speech); err != nil {
		return err
	}
	// A new name per attempt, as for synthesis jobs: a retry never
	// overwrites audio an earlier attempt may have recorded.
	key := rand.Text() + ".wav"
	if err := d.Messages.Put(ctx, key, &speech); err != nil {
		return fmt.Errorf("storing the speech: %w", err)
	}
	if err := d.Store.ready(ctx, messageID, lang, VoiceOwn, key); err != nil {
		_ = d.Messages.Delete(ctx, key) // nothing points at it
		return err
	}
	return nil
}

// DeliveryFailed records that a delivery has failed for good. If the
// translation was made and only the voice failed, the listeners still get the
// words, read by their phone; otherwise the message says it could not be
// translated, and its sender can try again.
func (d *Deliverer) DeliveryFailed(ctx context.Context, messageID, lang, _ string) error {
	return d.Store.failDelivery(ctx, messageID, lang)
}

// deliveryWork is what Deliver needs to know about a message and a language.
type deliveryWork struct {
	senderID   string
	kind       string
	lang       string // what the message was said in
	transcript string
	status     string // of the rendition
	text       string // the translation, if made
}

func (s *Store) delivery(ctx context.Context, messageID, lang string) (deliveryWork, error) {
	var w deliveryWork
	err := s.db.QueryRow(ctx, `
		SELECT m.sender_id, m.kind, m.lang, m.transcript, r.status, coalesce(r.text, '')
		FROM messages m JOIN renditions r ON r.message_id = m.id AND r.lang = $2
		WHERE m.id = $1`, messageID, lang,
	).Scan(&w.senderID, &w.kind, &w.lang, &w.transcript, &w.status, &w.text)
	if errors.Is(err, pgx.ErrNoRows) {
		return deliveryWork{}, ErrNoMessage
	}
	if err != nil {
		return deliveryWork{}, fmt.Errorf("reading a delivery: %w", err)
	}
	return w, nil
}

// The updates below return the rendition's new status and whether, if it is
// now ready, its listeners' phones are told. A voice note's are, when it is
// ready to hear. A text message's are when its words are ready, and not again
// when its voice, asked for later, is: by then they have read it.

func (s *Store) saveTranslation(ctx context.Context, messageID, lang, text string) error {
	return s.updateRendition(ctx, messageID, lang, `
		UPDATE renditions SET status = 'speaking', text = $3, updated_at = now()
		WHERE message_id = $1 AND lang = $2
		RETURNING status, false`, text)
}

// wordsReady makes a text message's translation ready to read, with no voice.
func (s *Store) wordsReady(ctx context.Context, messageID, lang, text string) error {
	return s.updateRendition(ctx, messageID, lang, `
		UPDATE renditions SET status = 'ready', text = $3, updated_at = now()
		WHERE message_id = $1 AND lang = $2
		RETURNING status, true`, text)
}

func (s *Store) ready(ctx context.Context, messageID, lang, voice, audioKey string) error {
	return s.updateRendition(ctx, messageID, lang, `
		UPDATE renditions r SET status = 'ready', voice = $3, audio_key = NULLIF($4, ''), updated_at = now()
		FROM messages m
		WHERE r.message_id = $1 AND r.lang = $2 AND m.id = r.message_id
		RETURNING r.status, m.kind = 'voice'`, voice, audioKey)
}

func (s *Store) failDelivery(ctx context.Context, messageID, lang string) error {
	return s.updateRendition(ctx, messageID, lang, `
		UPDATE renditions r SET
			status = CASE WHEN r.text IS NULL THEN 'failed' ELSE 'ready' END,
			voice  = CASE WHEN r.text IS NULL THEN NULL ELSE 'phone' END,
			updated_at = now()
		FROM messages m
		WHERE r.message_id = $1 AND r.lang = $2 AND r.status <> 'ready' AND m.id = r.message_id
		RETURNING r.status, m.kind = 'voice'`)
}

// updateRendition runs update, whose first two parameters are the message
// and the language and which returns the rendition's new status and whether
// to push it, and announces the change, together. A rendition now ready is
// also pushed to its listeners' phones, if the update says so.
func (s *Store) updateRendition(ctx context.Context, messageID, lang, update string, extra ...any) error {
	args := append([]any{messageID, lang}, extra...)
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		var status string
		var push bool
		err := tx.QueryRow(ctx, update, args...).Scan(&status, &push)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil // nothing changed
		}
		if err != nil {
			return err
		}
		if status == StatusReady && push {
			if err := s.jobs.EnqueuePushes(ctx, tx, messageID, []string{lang}); err != nil {
				return err
			}
		}
		return notifyMessage(ctx, tx, messageID)
	})
	if err != nil {
		return fmt.Errorf("updating a rendition: %w", err)
	}
	return nil
}

// masked is a word the translator hid as offensive (ADR 0035): Azure writes
// "***" in its place.
var masked = regexp.MustCompile(`\s*\*{3,}`)

// speakable is a translation as the voice says it: without the masked words,
// which would otherwise be read out as asterisks or as noise.
func speakable(text string) string {
	return strings.TrimSpace(masked.ReplaceAllString(text, ""))
}
