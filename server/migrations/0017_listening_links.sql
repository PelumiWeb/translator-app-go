-- Listening links (ADR 0042): a page on the website that plays something a
-- person said, translated, in their voice, to someone who has no account.

-- Who may make a link of a job's speech: the person who asked for it, when it
-- was made in their own kept voice. Never set for speech in an uploaded
-- voice, which could be anyone's. Cleared when the speech expires, an hour
-- after it was made, so that the words are not left linked to them.
ALTER TABLE jobs ADD COLUMN shareable_by uuid REFERENCES users (id) ON DELETE SET NULL;

CREATE TABLE listening_links (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    token_hash bytea NOT NULL UNIQUE, -- SHA-256: the token itself is only in the link
    sender_id  uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    lang       text NOT NULL,
    text       text NOT NULL,         -- the words, from the job that made the speech
    audio_key  text,                  -- a copy of the speech, among the links' files
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    -- Stopped by its sender: its words and audio are gone at once. The row
    -- stays until it would have expired, so that it counts in the day's limit.
    revoked_at timestamptz
);
CREATE INDEX listening_links_sender ON listening_links (sender_id, created_at);
CREATE INDEX listening_links_expiry ON listening_links (expires_at);

-- A report about a link, from someone who opened it: they have no account, so
-- it names no reporter. One open report a link, however often it is pressed.
ALTER TABLE reports ADD COLUMN link_id uuid;
CREATE UNIQUE INDEX reports_open_link ON reports (link_id) WHERE closed_at IS NULL;
