-- The free week is the server's, not Apple's (ADR 0044): it begins when the
-- account does, and asks for no payment details.

-- When it began; NULL for someone who has already had one. Accounts that exist
-- when this runs begin theirs now.
ALTER TABLE users ADD COLUMN free_week_started_at timestamptz DEFAULT now();

-- Who has had one, once their account is deleted, so that signing up again
-- does not bring another: a hash of the sign-in's ID, and nothing else.
CREATE TABLE free_weeks_used (
    identity_hash bytea PRIMARY KEY,
    used_at       timestamptz NOT NULL DEFAULT now()
);
