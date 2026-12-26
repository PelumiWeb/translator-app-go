-- What the server has sent to each paid engine in a month, for the monthly
-- budgets (checkpoint 18.12, ADR 0039). Units are what the engine charges
-- by: bytes of text for Fish Audio, characters for the translators, seconds
-- of audio for Groq. Kept as units, not money, so a price that changes does
-- not rewrite the past.
CREATE TABLE engine_use (
    engine text   NOT NULL,
    month  date   NOT NULL, -- its first day, in UTC
    units  bigint NOT NULL,
    -- The limit, in units, the owner was last told had been reached. Raising
    -- the budget changes the limit, so reaching the new one is told again.
    told_limit bigint,
    PRIMARY KEY (engine, month)
);

-- A sixth kind of job: telling the owner's phones something about the
-- server. input_text says what.
ALTER TABLE jobs DROP CONSTRAINT jobs_kind_check;
ALTER TABLE jobs ADD CONSTRAINT jobs_kind_check
    CHECK (kind IN ('transcribe', 'synthesize', 'deliver', 'push', 'report', 'notice'));
