// Package queue is the job queue: a Postgres-backed store and the worker
// pool that drains it.
package queue

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
)

// Sentinel errors: callers compare with errors.Is instead of matching text.
var (
	ErrNoJobs        = errors.New("queue: no job is ready")
	ErrNotProcessing = errors.New("queue: job is not being processed")
	ErrJobNotFound   = errors.New("queue: job not found")
	ErrNotReady      = errors.New("queue: the job has not produced its result yet")
)

// msPerCharacter is how long speech not yet made is counted as, a character
// of its words at a time, until its real length is known. The voice_use view
// (migration 0015) counts it the same way.
const msPerCharacter = 80

// Kinds of job. All travel through the same queue; a worker looks at the
// kind to decide what to do with one.
const (
	KindTranscribe = "transcribe"
	KindSynthesize = "synthesize"
	KindDeliver    = "deliver" // a room message, for the listeners of one language
	KindPush       = "push"    // telling those listeners' phones it is ready
	KindReport     = "report"  // telling the owner's phones a report came in
	KindNotice     = "notice"  // telling the owner's phones something about the server
)

// Job statuses, as stored in jobs.status.
const (
	StatusQueued     = "queued"
	StatusProcessing = "processing"
	StatusDone       = "done"
	StatusFailed     = "failed"
)

// Event types, also used as the SSE event names.
const (
	EventQueued     = "queued"
	EventProcessing = "processing"
	EventPartial    = "partial"
	EventDone       = "done"
	EventError      = "error"
)

// Job is what a worker needs to process one claimed job.
type Job struct {
	ID   string
	Kind string // KindTranscribe, KindSynthesize, KindDeliver, KindPush, KindReport or KindNotice

	// AudioKey is the stored audio the job works from: the speech to
	// transcribe, or the voice sample to imitate. Empty for a delivery,
	// whose message keeps its own audio.
	AudioKey string

	SourceLang string // transcription: the language spoken
	TargetLang string // synthesis, delivery and push: the language to speak in
	Text       string // synthesis: what to say; notice: what to tell the owner
	VoiceText  string // synthesis: the words read in the voice sample; empty for the English passage
	MessageID  string // delivery and push: the message
	ReportID   string // report: the report the owner is told of
	UserID     string // synthesis: who asked, while it is being made; empty for no one
	// ShareableBy is, for synthesis, who may make a listening link of it.
	ShareableBy string

	Attempt     int // 1 on the first try
	MaxAttempts int // the job fails for good once Attempt reaches this
}

// Event is one entry in a job's history. Seq counts 1, 2, 3 ... per job.
type Event struct {
	JobID   string
	Seq     int
	Type    string
	Payload json.RawMessage
}

// eventsChannel is the Postgres NOTIFY channel on which every new event is
// announced. See Listener.
const eventsChannel = "job_events"

type Store struct {
	pool *pgxpool.Pool
}

func NewStore(pool *pgxpool.Pool) *Store {
	return &Store{pool: pool}
}

// Enqueue adds a transcription job and its first event, and returns the job id.
func (s *Store) Enqueue(ctx context.Context, sourceLang, audioKey string) (string, error) {
	id, _, err := s.EnqueueOnce(ctx, sourceLang, audioKey, "")
	return id, err
}

// EnqueueOnce adds a transcription job unless one was already created with
// the same idempotency key, in which case it returns that job's id and
// created is false. An empty key means "always create".
//
// This is what makes a retried upload safe. The check and the insert are one
// statement backed by a unique index, so two attempts arriving together
// cannot both create a job; checking first and inserting second could.
func (s *Store) EnqueueOnce(ctx context.Context, sourceLang, audioKey, idempotencyKey string) (id string, created bool, err error) {
	return s.enqueue(ctx, Job{Kind: KindTranscribe, SourceLang: sourceLang, AudioKey: audioKey}, idempotencyKey, nil)
}

// Synthesis asks for text to be spoken in the voice heard in a stored sample.
type Synthesis struct {
	// UserID is who asked, when their speech is to count against their
	// allowance, with their voice notes (the voice_use view); "" otherwise.
	UserID     string
	TargetLang string // the language to speak in
	Text       string // what to say
	VoiceKey   string // the stored voice sample
	VoiceText  string // the words read in it; "" for the English passage
	// ShareableBy is who may make a listening link of the speech: the user,
	// when VoiceKey is their own kept voice; "" for no one (ADR 0042).
	ShareableBy string
	// Allowance, when set, refuses the request once UserID has used up the
	// voice it includes.
	Allowance *allowance.Allowance
}

// EnqueueSynthesis adds a job to speak the text of req. The idempotency key
// works as in EnqueueOnce. With an allowance that is used up it returns
// allowance.ErrTrial, ErrMonth or ErrDay and adds nothing; a repeat of a request already let
// through gets its job, whatever is left.
func (s *Store) EnqueueSynthesis(ctx context.Context, req Synthesis, idempotencyKey string) (id string, created bool, err error) {
	job := Job{Kind: KindSynthesize, TargetLang: req.TargetLang, Text: req.Text, VoiceText: req.VoiceText, AudioKey: req.VoiceKey, UserID: req.UserID, ShareableBy: req.ShareableBy}
	return s.enqueue(ctx, job, idempotencyKey, req.Allowance)
}

// EnqueueDeliveries adds a job for each language in langs, to deliver the
// message to the listeners of that language. It runs in the caller's
// transaction, the one that adds the message, so that a message never exists
// without the work to deliver it, nor the work without the message.
func (s *Store) EnqueueDeliveries(ctx context.Context, tx pgx.Tx, messageID string, langs []string) error {
	if err := enqueueForMessage(ctx, tx, KindDeliver, messageID, langs); err != nil {
		return fmt.Errorf("enqueueing a delivery: %w", err)
	}
	return nil
}

// EnqueuePushes adds a job for each language in langs, to tell the phones of
// that language's listeners that the message is ready for them. It runs in
// the caller's transaction, the one that makes the message ready, so the
// phones hear of it if and only if it happened.
func (s *Store) EnqueuePushes(ctx context.Context, tx pgx.Tx, messageID string, langs []string) error {
	if err := enqueueForMessage(ctx, tx, KindPush, messageID, langs); err != nil {
		return fmt.Errorf("enqueueing a push: %w", err)
	}
	return nil
}

// EnqueueReportNotice adds a job to tell the owner's phones that a report came
// in. It runs in the caller's transaction, the one that records the report.
func (s *Store) EnqueueReportNotice(ctx context.Context, tx pgx.Tx, reportID string) error {
	var id string
	err := tx.QueryRow(ctx, `
		INSERT INTO jobs (status, kind, audio_path, report_id)
		VALUES ('queued', $1, '', $2)
		RETURNING id`,
		KindReport, reportID,
	).Scan(&id)
	if err == nil {
		_, err = insertEvent(ctx, tx, id, EventQueued, struct{}{})
	}
	if err != nil {
		return fmt.Errorf("enqueueing a report notice: %w", err)
	}
	return nil
}

// EnqueueOwnerNotice adds a job to tell the owner's phones text, in the
// caller's transaction.
func (s *Store) EnqueueOwnerNotice(ctx context.Context, tx pgx.Tx, text string) error {
	var id string
	err := tx.QueryRow(ctx, `
		INSERT INTO jobs (status, kind, audio_path, input_text)
		VALUES ('queued', $1, '', $2)
		RETURNING id`,
		KindNotice, text,
	).Scan(&id)
	if err == nil {
		_, err = insertEvent(ctx, tx, id, EventQueued, struct{}{})
	}
	if err != nil {
		return fmt.Errorf("enqueueing a notice: %w", err)
	}
	return nil
}

func enqueueForMessage(ctx context.Context, tx pgx.Tx, kind, messageID string, langs []string) error {
	for _, lang := range langs {
		var id string
		err := tx.QueryRow(ctx, `
			INSERT INTO jobs (status, kind, audio_path, target_lang, message_id)
			VALUES ('queued', $1, '', $2, $3)
			RETURNING id`,
			kind, lang, messageID,
		).Scan(&id)
		if err != nil {
			return err
		}
		if _, err := insertEvent(ctx, tx, id, EventQueued, struct{}{}); err != nil {
			return err
		}
	}
	return nil
}

// enqueue adds job, unless one was already created with the same
// idempotency key. With an allowance, a new job is added only while the
// job's user has some of it left.
func (s *Store) enqueue(ctx context.Context, job Job, idempotencyKey string, allowed *allowance.Allowance) (id string, created bool, err error) {
	// BeginFunc commits if the function returns nil and rolls back if it
	// returns an error, so the job and its "queued" event exist together or
	// not at all.
	err = pgx.BeginFunc(ctx, s.pool, func(tx pgx.Tx) error {
		if allowed != nil {
			// A repeat of a request already let through gets its job back,
			// even past the allowance: it was let through before.
			if idempotencyKey != "" {
				err := tx.QueryRow(ctx, "SELECT id FROM jobs WHERE idempotency_key = $1", idempotencyKey).Scan(&id)
				if err == nil {
					return nil
				}
				if !errors.Is(err, pgx.ErrNoRows) {
					return err
				}
			}
			// The rooms store locks the same row to add a voice note, so
			// requests and notes take turns too.
			if err := allowed.Lock(ctx, tx); err != nil {
				return err
			}
			if err := allowed.CheckVoice(ctx, tx, 1); err != nil {
				return err
			}
		}
		// NULLIF stores an empty value as NULL: a column that does not apply
		// to this kind of job, or a missing key, which the unique index
		// ignores.
		err := tx.QueryRow(ctx, `
			INSERT INTO jobs (status, kind, audio_path, source_lang, target_lang, input_text, voice_text, idempotency_key, user_id, shareable_by)
			VALUES ('queued', $1, $2, NULLIF($3, ''), NULLIF($4, ''), NULLIF($5, ''), NULLIF($6, ''), NULLIF($7, ''), NULLIF($8, '')::uuid, NULLIF($9, '')::uuid)
			ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING
			RETURNING id`,
			job.Kind, job.AudioKey, job.SourceLang, job.TargetLang, job.Text, job.VoiceText, idempotencyKey, job.UserID, job.ShareableBy,
		).Scan(&id)
		if errors.Is(err, pgx.ErrNoRows) {
			// The insert was skipped: a job with this key exists. If another
			// attempt was inserting it at this very moment, ON CONFLICT
			// waited for it to commit, so this read finds it.
			return tx.QueryRow(ctx, "SELECT id FROM jobs WHERE idempotency_key = $1", idempotencyKey).Scan(&id)
		}
		if err != nil {
			return err
		}
		created = true
		_, err = insertEvent(ctx, tx, id, EventQueued, struct{}{})
		return err
	})
	if err != nil {
		return "", false, fmt.Errorf("enqueueing job: %w", err)
	}
	return id, created, nil
}

// Claim takes the oldest ready job for the caller, or returns ErrNoJobs.
//
// FOR UPDATE SKIP LOCKED is what makes this safe with many workers: a row
// another worker is claiming right now is skipped instead of waited for, so
// two workers never get the same job and never queue up behind each other.
//
// The transaction is short. After it commits, the job is protected by its
// status and the locked_until lease, not by a row lock, so no database
// connection is held while the provider runs.
func (s *Store) Claim(ctx context.Context, lease time.Duration) (Job, error) {
	var job Job
	err := pgx.BeginFunc(ctx, s.pool, func(tx pgx.Tx) error {
		err := tx.QueryRow(ctx, `
			UPDATE jobs
			SET status = 'processing',
			    attempts = attempts + 1,
			    locked_until = now() + $1::interval,
			    updated_at = now()
			WHERE id = (
				SELECT id FROM jobs
				WHERE status = 'queued' AND run_at <= now()
				ORDER BY run_at
				FOR UPDATE SKIP LOCKED
				LIMIT 1
			)
			RETURNING id, kind, audio_path, attempts, max_attempts,
			          COALESCE(source_lang, ''), COALESCE(target_lang, ''), COALESCE(input_text, ''),
			          COALESCE(voice_text, ''), COALESCE(message_id::text, ''), COALESCE(report_id::text, '')`,
			lease,
		).Scan(&job.ID, &job.Kind, &job.AudioKey, &job.Attempt, &job.MaxAttempts,
			&job.SourceLang, &job.TargetLang, &job.Text, &job.VoiceText, &job.MessageID, &job.ReportID)
		if err != nil {
			return err
		}
		_, err = insertEvent(ctx, tx, job.ID, EventProcessing, map[string]int{"attempt": job.Attempt})
		return err
	})
	// UPDATE ... RETURNING that matched nothing yields no row.
	if errors.Is(err, pgx.ErrNoRows) {
		return Job{}, ErrNoJobs
	}
	if err != nil {
		return Job{}, fmt.Errorf("claiming job: %w", err)
	}
	return job, nil
}

// AppendEvent records an event for a job, for example a partial transcript.
func (s *Store) AppendEvent(ctx context.Context, jobID, eventType string, payload any) (Event, error) {
	event, err := insertEvent(ctx, s.pool, jobID, eventType, payload)
	if err != nil {
		return Event{}, fmt.Errorf("appending %s event: %w", eventType, err)
	}
	return event, nil
}

// The methods below end or extend one attempt at a job. Each takes the Job
// that Claim returned and only acts if that attempt still owns the job:
//
//	WHERE id = $1 AND status = 'processing' AND attempts = $2
//
// The attempt number works as a fencing token. If a worker stalls, its lease
// runs out, and the job is handed to another worker, the job's attempts
// column moves on. When the first worker wakes up and tries to write, its old
// number no longer matches and nothing happens. Checking the status alone
// would not be enough: the job is 'processing' again, for someone else.

// Complete marks the job as done and stores its transcript.
func (s *Store) Complete(ctx context.Context, job Job, text, language string) error {
	return s.finish(ctx, job, `
		UPDATE jobs
		SET status = 'done', result_text = $3, locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		[]any{text},
		EventDone, map[string]string{"text": text, "language": language},
	)
}

// CompleteSynthesis marks a synthesis job as done and records where its
// audio is stored. Speech someone asked for is counted as theirs, by its
// length (speechMS), and the job forgets who asked, so its words are not left
// linked to them.
func (s *Store) CompleteSynthesis(ctx context.Context, job Job, resultKey string, speechMS int) error {
	countIt := func(ctx context.Context, tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			INSERT INTO interpreter_speech (user_id, speech_ms, created_at)
			SELECT user_id, $3, created_at FROM jobs
			WHERE id = $1 AND status = 'processing' AND attempts = $2 AND user_id IS NOT NULL`,
			job.ID, job.Attempt, speechMS,
		)
		return err
	}
	return s.finishAfter(ctx, job, countIt, `
		UPDATE jobs
		SET status = 'done', result_path = $3, user_id = NULL, locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		[]any{resultKey},
		// No URL here: where the audio is served from is the API's business.
		EventDone, struct{}{},
	)
}

// CompleteDelivery marks a delivery or push job as done. What it did is
// recorded with the message, by the rooms package.
func (s *Store) CompleteDelivery(ctx context.Context, job Job) error {
	return s.finish(ctx, job, `
		UPDATE jobs
		SET status = 'done', locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		nil,
		EventDone, struct{}{},
	)
}

// Fail marks the job as failed for good. Speech that was never made counts
// for no one, so the job forgets who asked.
func (s *Store) Fail(ctx context.Context, job Job, message string) error {
	return s.finish(ctx, job, `
		UPDATE jobs
		SET status = 'failed', last_error = $3, user_id = NULL, shareable_by = NULL, locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		[]any{message},
		EventError, map[string]string{"message": message},
	)
}

// Retry puts the job back in the queue to run again after delay. The attempt
// it just used still counts.
//
// The event is "queued", not "error": to a client following the job, "error"
// means it is over, and this job is not.
func (s *Store) Retry(ctx context.Context, job Job, message string, delay time.Duration) error {
	return s.finish(ctx, job, `
		UPDATE jobs
		SET status = 'queued', run_at = now() + $4::interval, last_error = $3,
		    locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		[]any{message, delay},
		EventQueued, map[string]any{
			"reason":      "retry",
			"error":       message,
			"retry_in_ms": delay.Milliseconds(),
		},
	)
}

// Release puts the job back in the queue without counting the attempt. Used
// when the server shuts down in the middle of a job.
func (s *Store) Release(ctx context.Context, job Job) error {
	return s.finish(ctx, job, `
		UPDATE jobs
		SET status = 'queued', attempts = attempts - 1, locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		nil,
		EventQueued, map[string]string{"reason": "requeued"},
	)
}

// Postpone puts the job back in the queue to run again after delay, without
// counting the attempt: what it waits for has nothing to do with the job, and
// may take days (provider.Postpone).
func (s *Store) Postpone(ctx context.Context, job Job, message string, delay time.Duration) error {
	return s.finish(ctx, job, `
		UPDATE jobs
		SET status = 'queued', attempts = attempts - 1, run_at = now() + $4::interval, last_error = $3,
		    locked_until = NULL, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		[]any{message, delay},
		EventQueued, map[string]string{"reason": "postponed"},
	)
}

// finish runs a status change and records its event in one transaction. The
// update's first two parameters are always the job id and the attempt; extra
// holds the rest, from $3 on.
func (s *Store) finish(ctx context.Context, job Job, update string, extra []any, eventType string, payload any) error {
	return s.finishAfter(ctx, job, nil, update, extra, eventType, payload)
}

// finishAfter is finish with before, when it is not nil, run first in the
// same transaction: if the update finds the attempt no longer owns the job,
// what before did is rolled back with it.
func (s *Store) finishAfter(ctx context.Context, job Job, before func(context.Context, pgx.Tx) error, update string, extra []any, eventType string, payload any) error {
	args := append([]any{job.ID, job.Attempt}, extra...)

	err := pgx.BeginFunc(ctx, s.pool, func(tx pgx.Tx) error {
		if before != nil {
			if err := before(ctx, tx); err != nil {
				return err
			}
		}
		tag, err := tx.Exec(ctx, update, args...)
		if err != nil {
			return err
		}
		// No row changed means this attempt no longer owns the job.
		if tag.RowsAffected() == 0 {
			return ErrNotProcessing
		}
		_, err = insertEvent(ctx, tx, job.ID, eventType, payload)
		return err
	})
	if err != nil {
		return fmt.Errorf("recording %s for job %s: %w", eventType, job.ID, err)
	}
	return nil
}

// ExtendLease pushes the job's lease out to lease from now. A worker calls it
// regularly while it works, as a heartbeat: "still here, still on it". It
// returns ErrNotProcessing if this attempt no longer owns the job.
func (s *Store) ExtendLease(ctx context.Context, job Job, lease time.Duration) error {
	tag, err := s.pool.Exec(ctx, `
		UPDATE jobs
		SET locked_until = now() + $3::interval, updated_at = now()
		WHERE id = $1 AND status = 'processing' AND attempts = $2`,
		job.ID, job.Attempt, lease,
	)
	if err != nil {
		return fmt.Errorf("extending lease of job %s: %w", job.ID, err)
	}
	if tag.RowsAffected() == 0 {
		return ErrNotProcessing
	}
	return nil
}

// leaseExpiredMessage is stored as the job's last_error when its worker
// went silent.
const leaseExpiredMessage = "the worker stopped before finishing the job"

// RequeueExpired finds jobs whose worker has stopped renewing its lease,
// which means it crashed or hung, and puts them back in the queue. It
// returns how many jobs it touched.
//
// The lost attempt counts. Otherwise a job that crashes every worker that
// touches it would be handed out forever; this way it fails after
// max_attempts like any other.
func (s *Store) RequeueExpired(ctx context.Context) (int, error) {
	// One row of the UPDATE's RETURNING clause.
	type expired struct {
		ID     string
		Status string
	}

	var count int
	err := pgx.BeginFunc(ctx, s.pool, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			UPDATE jobs
			SET status = CASE WHEN attempts < max_attempts THEN 'queued' ELSE 'failed' END,
			    -- As in Fail: speech that will never be made counts for no one.
			    user_id = CASE WHEN attempts < max_attempts THEN user_id END,
			    run_at = now(),
			    last_error = $1,
			    locked_until = NULL,
			    updated_at = now()
			WHERE status = 'processing' AND locked_until < now()
			RETURNING id, status`,
			leaseExpiredMessage,
		)
		if err != nil {
			return err
		}
		// CollectRows reads every row and closes the result. That has to
		// happen before the inserts below: a connection can only run one
		// query at a time.
		jobs, err := pgx.CollectRows(rows, pgx.RowToStructByPos[expired])
		if err != nil {
			return err
		}

		for _, job := range jobs {
			if job.Status == StatusQueued {
				_, err = insertEvent(ctx, tx, job.ID, EventQueued, map[string]string{"reason": "lease_expired"})
			} else {
				_, err = insertEvent(ctx, tx, job.ID, EventError, map[string]string{"message": leaseExpiredMessage})
			}
			if err != nil {
				return err
			}
		}
		count = len(jobs)
		return nil
	})
	if err != nil {
		return 0, fmt.Errorf("requeueing expired jobs: %w", err)
	}
	return count, nil
}

// ResultAudio returns the storage key of a synthesis job's audio.
//
// It returns ErrJobNotFound if there is no such synthesis job, and
// ErrNotReady if the job exists but has no audio: it is still running, it
// failed, or its audio has already been cleaned up.
func (s *Store) ResultAudio(ctx context.Context, jobID string) (string, error) {
	var key *string // a pointer, because the column is NULL until the job is done
	err := s.pool.QueryRow(ctx,
		"SELECT result_path FROM jobs WHERE id = $1 AND kind = $2", jobID, KindSynthesize,
	).Scan(&key)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrJobNotFound
	}
	if err != nil {
		return "", fmt.Errorf("reading job result: %w", err)
	}
	if key == nil {
		return "", ErrNotReady
	}
	return *key, nil
}

// Speech is what a synthesis job made: the words, their language, and the
// storage key of the audio.
type Speech struct {
	Text     string
	Lang     string
	AudioKey string
}

// ShareableSpeech returns what a finished job spoke, when userID asked for it
// and it was made in their own kept voice; otherwise ErrJobNotFound, also once
// its audio has expired.
func (s *Store) ShareableSpeech(ctx context.Context, jobID, userID string) (Speech, error) {
	var speech Speech
	err := s.pool.QueryRow(ctx, `
		SELECT input_text, target_lang, result_path FROM jobs
		WHERE id = $1 AND kind = $2 AND shareable_by = $3 AND result_path IS NOT NULL`, jobID, KindSynthesize, userID,
	).Scan(&speech.Text, &speech.Lang, &speech.AudioKey)
	if errors.Is(err, pgx.ErrNoRows) {
		return Speech{}, ErrJobNotFound
	}
	if err != nil {
		return Speech{}, fmt.Errorf("reading speech to share: %w", err)
	}
	return speech, nil
}

// TakeExpiredResults forgets the audio of synthesis jobs that finished more
// than olderThan ago, and who could share it, and returns its storage keys, for the caller to delete.
// A client has that long to fetch what it asked for.
func (s *Store) TakeExpiredResults(ctx context.Context, olderThan time.Duration) ([]string, error) {
	// The CTE reads the old values before the update clears them: RETURNING
	// on its own would give back the new, empty ones.
	rows, err := s.pool.Query(ctx, `
		WITH expired AS (
			SELECT id, result_path FROM jobs
			WHERE result_path IS NOT NULL AND updated_at < now() - $1::interval
			FOR UPDATE SKIP LOCKED
		)
		UPDATE jobs SET result_path = NULL, shareable_by = NULL
		FROM expired WHERE jobs.id = expired.id
		RETURNING expired.result_path`,
		olderThan,
	)
	if err != nil {
		return nil, fmt.Errorf("finding expired results: %w", err)
	}
	keys, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		return nil, fmt.Errorf("finding expired results: %w", err)
	}
	return keys, nil
}

// Status returns a job's current status, or ErrJobNotFound.
func (s *Store) Status(ctx context.Context, jobID string) (string, error) {
	var status string
	err := s.pool.QueryRow(ctx, "SELECT status FROM jobs WHERE id = $1", jobID).Scan(&status)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrJobNotFound
	}
	if err != nil {
		return "", fmt.Errorf("reading job status: %w", err)
	}
	return status, nil
}

// Events returns a job's events with seq greater than afterSeq, in order.
// Pass 0 for the full history.
func (s *Store) Events(ctx context.Context, jobID string, afterSeq int) ([]Event, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT job_id, seq, type, payload
		FROM job_events
		WHERE job_id = $1 AND seq > $2
		ORDER BY seq`,
		jobID, afterSeq,
	)
	if err != nil {
		return nil, fmt.Errorf("reading events: %w", err)
	}
	// RowToStructByPos fills Event's fields in the order of the columns.
	events, err := pgx.CollectRows(rows, pgx.RowToStructByPos[Event])
	if err != nil {
		return nil, fmt.Errorf("reading events: %w", err)
	}
	return events, nil
}

// Event returns one event of a job, or ErrJobNotFound if there is none with
// that seq.
func (s *Store) Event(ctx context.Context, jobID string, seq int) (Event, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT job_id, seq, type, payload
		FROM job_events
		WHERE job_id = $1 AND seq = $2`,
		jobID, seq,
	)
	if err != nil {
		return Event{}, fmt.Errorf("reading event: %w", err)
	}
	event, err := pgx.CollectExactlyOneRow(rows, pgx.RowToStructByPos[Event])
	if errors.Is(err, pgx.ErrNoRows) {
		return Event{}, ErrJobNotFound
	}
	if err != nil {
		return Event{}, fmt.Errorf("reading event: %w", err)
	}
	return event, nil
}

// querier is satisfied by both *pgxpool.Pool and pgx.Tx, so insertEvent can
// run on its own or as part of a larger transaction.
type querier interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

// insertEvent records an event and announces it, in one statement.
//
// pg_notify is part of the transaction it runs in: Postgres delivers the
// notification when that transaction commits, and never if it rolls back. So
// a listener cannot hear about an event that does not exist, and "commit,
// then publish" is enforced by the database instead of by careful code.
//
// The notification carries only "<job id> <seq>". The table is the record;
// the notification just says where to look. That also keeps it far below
// Postgres's 8000 byte limit for a notification, whatever the payload size.
func insertEvent(ctx context.Context, q querier, jobID, eventType string, payload any) (Event, error) {
	body, err := json.Marshal(payload)
	if err != nil {
		return Event{}, fmt.Errorf("encoding payload: %w", err)
	}

	event := Event{JobID: jobID, Type: eventType}
	var notified bool // pg_notify returns nothing; this only gives Scan a place to put it
	// The next seq is computed in the same statement as the insert. Only
	// one worker owns a job at a time, so two writers do not race for the
	// same number; if they ever did, the primary key would reject one.
	//
	// The payload is read back because jsonb storage reformats JSON (spacing
	// and key order), so every reader sees the same bytes.
	err = q.QueryRow(ctx, `
		WITH inserted AS (
			INSERT INTO job_events (job_id, seq, type, payload)
			SELECT $1, COALESCE(MAX(seq), 0) + 1, $2, $3
			FROM job_events
			WHERE job_id = $1
			RETURNING job_id, seq, payload
		)
		SELECT seq, payload, pg_notify($4, job_id::text || ' ' || seq::text)::text IS NOT NULL
		FROM inserted`,
		jobID, eventType, body, eventsChannel,
	).Scan(&event.Seq, &event.Payload, &notified)
	if err != nil {
		return Event{}, err
	}
	return event, nil
}
