-- The Duo plan (ADR 0043): one person pays, and one other person sends on the
-- same subscription and the same month's amount.

-- An invitation to a payer's second seat, then the seat once it is accepted,
-- then the record of who held it: its use still counts in the month it was
-- made in.
CREATE TABLE duo_seats (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    payer_id   uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    -- NULL once their account is deleted: the row stays, so that the seat
    -- cannot be passed on more often than it may.
    member_id  uuid REFERENCES users (id) ON DELETE SET NULL,
    invited_at timestamptz NOT NULL DEFAULT now(),
    joined_at  timestamptz, -- when they accepted
    left_at    timestamptz, -- left, removed, declined or withdrawn
    CHECK (payer_id <> member_id)
);
-- One invitation or seat a payer, and one seat a person. Invitations are not
-- limited to one a person: several people may ask.
CREATE UNIQUE INDEX duo_seats_payer ON duo_seats (payer_id) WHERE left_at IS NULL AND member_id IS NOT NULL;
CREATE UNIQUE INDEX duo_seats_member ON duo_seats (member_id) WHERE joined_at IS NOT NULL AND left_at IS NULL;
CREATE INDEX duo_seats_held ON duo_seats (payer_id, joined_at);
CREATE INDEX duo_seats_invited ON duo_seats (member_id) WHERE left_at IS NULL;
