-- The interpreter's speech in a person's own voice counts against the free
-- trial's minutes, with their voice notes (ADR 0034, addendum of 2026-12-16).

-- Who asked for a piece of speech, while it is being made. Cleared when it is
-- done or has failed for good, so the words are not left linked to them.
ALTER TABLE jobs ADD COLUMN user_id uuid REFERENCES users (id) ON DELETE SET NULL;
CREATE INDEX jobs_speech_asked ON jobs (user_id) WHERE user_id IS NOT NULL;

-- How long each piece of the interpreter's speech was, and when it was asked
-- for. Its words are not kept here.
CREATE TABLE interpreter_speech (
    user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    speech_ms  int         NOT NULL,
    created_at timestamptz NOT NULL
);
CREATE INDEX interpreter_speech_user ON interpreter_speech (user_id, created_at);

-- Every stretch of a person's voice that counts against the free trial: their
-- voice notes, the interpreter's speech, and speech still being made. Speech
-- not yet made counts at 80 ms a character of its words, about the pace of
-- speech in a Latin script, until its real length is known. Counting it
-- means requests sent at once cannot all slip under the cap.
CREATE VIEW voice_use AS
    SELECT sender_id AS user_id, created_at, duration_ms AS ms
    FROM messages WHERE kind = 'voice'
    UNION ALL
    SELECT user_id, created_at, speech_ms
    FROM interpreter_speech
    UNION ALL
    SELECT user_id, created_at, char_length(input_text) * 80
    FROM jobs WHERE user_id IS NOT NULL AND status IN ('queued', 'processing');
