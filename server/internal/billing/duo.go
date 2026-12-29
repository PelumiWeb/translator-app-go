package billing

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
)

// The Duo plan's second seat (ADR 0043). Apple knows one subscriber; who
// sends beside them is kept here.

// ProductDuo is the Duo plan in App Store Connect. Any other product is Solo.
const ProductDuo = "com.pelumi.shinar.duo.monthly"

// Plan is what a subscription includes.
type Plan string

const (
	PlanSolo Plan = "solo"
	PlanDuo  Plan = "duo"
)

func planOf(productID string) Plan {
	if productID == ProductDuo {
		return PlanDuo
	}
	return PlanSolo
}

// seatHolders is how many different people may hold a payer's second seat in
// one month: the first, and one change.
const seatHolders = 2

var (
	// ErrNoDuo means the person has no Duo plan of their own to invite to.
	ErrNoDuo = errors.New("billing: no Duo plan")
	// ErrNoMember means there is no such person to invite, or one has blocked
	// the other.
	ErrNoMember = errors.New("billing: no such person to invite")
	// ErrSeatTaken means someone holds the seat, or is invited to it.
	ErrSeatTaken = errors.New("billing: the seat is taken")
	// ErrSeatChanged means the seat has changed hands as often as one month
	// allows.
	ErrSeatChanged = errors.New("billing: the seat has already changed this month")
	// ErrNoInvitation means the invitation was withdrawn, or the plan ended.
	ErrNoInvitation = errors.New("billing: no such invitation")
	// ErrOwnDuo means the person pays for a Duo plan themselves.
	ErrOwnDuo = errors.New("billing: they have a Duo plan of their own")
	// ErrOtherSeat means the person holds a seat in someone else's plan.
	ErrOtherSeat = errors.New("billing: they are in another Duo plan")
)

// Person is someone in a Duo plan, as the other is shown them.
type Person struct {
	ID, DisplayName, Handle string
}

// Invitation is one to a payer's second seat, as the invited person sees it.
type Invitation struct {
	ID        string
	From      Person
	InvitedAt time.Time
}

// Duo is where someone stands with Duo plans.
type Duo struct {
	// Payer says that they pay for a Duo plan that works now, and Member that
	// they hold the second seat of someone's.
	Payer, Member bool
	// With is the other person: who holds the seat or is invited to it, or
	// who pays. Joined says that the seat is accepted.
	With   *Person
	Joined bool
	// PaysToo says that a member has a subscription of their own that will
	// renew, which the seat makes unnecessary.
	PaysToo bool
	// Invitations are those waiting for their answer.
	Invitations []Invitation
}

// querier is a pool or a transaction.
type querier interface {
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

// shares is whose use counts against a payer's period: their own, and that of
// everyone who has held the second seat in it, for the time they held it. A
// seat that changes hands so brings no new minutes.
func shares(ctx context.Context, q querier, payerID string, since time.Time) ([]allowance.Share, error) {
	rows, err := q.Query(ctx, `
		SELECT member_id, joined_at, left_at FROM duo_seats
		WHERE payer_id = $1 AND member_id IS NOT NULL AND joined_at IS NOT NULL AND (left_at IS NULL OR left_at > $2)
		ORDER BY joined_at`, payerID, since)
	if err != nil {
		return nil, fmt.Errorf("reading a plan's seats: %w", err)
	}
	held, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (allowance.Share, error) {
		var s allowance.Share
		var left *time.Time
		err := row.Scan(&s.UserID, &s.From, &left)
		if s.From.Before(since) {
			s.From = since
		}
		if left != nil {
			s.Until = *left
		}
		return s, err
	})
	if err != nil {
		return nil, fmt.Errorf("reading a plan's seats: %w", err)
	}
	return append([]allowance.Share{{UserID: payerID, From: since}}, held...), nil
}

// seatPayer is who pays for the seat userID holds, or empty.
func seatPayer(ctx context.Context, q querier, userID string) (string, error) {
	var payer string
	err := q.QueryRow(ctx,
		`SELECT payer_id FROM duo_seats WHERE member_id = $1 AND joined_at IS NOT NULL AND left_at IS NULL`, userID,
	).Scan(&payer)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return "", fmt.Errorf("reading a seat: %w", err)
	}
	return payer, nil
}

// worksAsDuo reports whether the subscription of its owner lets two send.
func (a Access) worksAsDuo() bool { return a.CanSend() && a.Plan == PlanDuo }

// Duo says where userID stands with Duo plans at now.
func (s *Store) Duo(ctx context.Context, userID string, now time.Time) (Duo, error) {
	var d Duo
	own, err := ownAccess(ctx, s.db, userID, now)
	if err != nil {
		return Duo{}, err
	}
	if own.worksAsDuo() {
		d.Payer = true
		var p Person
		err := s.db.QueryRow(ctx, `
			SELECT u.id, u.display_name, coalesce(u.handle, ''), d.joined_at IS NOT NULL
			FROM duo_seats d JOIN users u ON u.id = d.member_id
			WHERE d.payer_id = $1 AND d.left_at IS NULL`, userID,
		).Scan(&p.ID, &p.DisplayName, &p.Handle, &d.Joined)
		switch {
		case err == nil:
			d.With = &p
		case !errors.Is(err, pgx.ErrNoRows):
			return Duo{}, fmt.Errorf("reading a plan's seat: %w", err)
		}
	}

	rows, err := s.db.Query(ctx, `
		SELECT d.id, d.invited_at, d.joined_at IS NOT NULL, u.id, u.display_name, coalesce(u.handle, '')
		FROM duo_seats d JOIN users u ON u.id = d.payer_id
		WHERE d.member_id = $1 AND d.left_at IS NULL
		ORDER BY d.invited_at DESC`, userID)
	if err != nil {
		return Duo{}, fmt.Errorf("reading invitations: %w", err)
	}
	type asked struct {
		Invitation
		joined bool
	}
	all, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (asked, error) {
		var i asked
		err := row.Scan(&i.ID, &i.InvitedAt, &i.joined, &i.From.ID, &i.From.DisplayName, &i.From.Handle)
		return i, err
	})
	if err != nil {
		return Duo{}, fmt.Errorf("reading invitations: %w", err)
	}
	for _, i := range all {
		// One whose payer's plan has ended waits, unseen, until it works again.
		payer, err := ownAccess(ctx, s.db, i.From.ID, now)
		if err != nil {
			return Duo{}, err
		}
		switch {
		case !payer.worksAsDuo():
		case i.joined:
			d.Member, d.Joined, d.With = true, true, &i.From
			d.PaysToo = own.CanSend() && own.Renews
		default:
			d.Invitations = append(d.Invitations, i.Invitation)
		}
	}
	return d, nil
}

// Invite asks memberID to take the second seat of payerID's Duo plan. They
// answer with Accept or Leave.
func (s *Store) Invite(ctx context.Context, payerID, memberID string, now time.Time) error {
	return s.seatChange(ctx, "inviting to a plan", func(tx pgx.Tx) error {
		payer, err := lockPayer(ctx, tx, payerID, now)
		if err != nil {
			return err
		}
		if !payer.worksAsDuo() {
			return ErrNoDuo
		}
		var known, blocked, taken bool
		if err := tx.QueryRow(ctx, `
			SELECT EXISTS (SELECT 1 FROM users WHERE id = $2 AND id <> $1 AND suspended_at IS NULL),
			       EXISTS (SELECT 1 FROM blocks WHERE (blocker_id = $1 AND blocked_id = $2) OR (blocker_id = $2 AND blocked_id = $1)),
			       EXISTS (SELECT 1 FROM duo_seats WHERE payer_id = $1 AND left_at IS NULL AND member_id IS NOT NULL)`,
			payerID, memberID,
		).Scan(&known, &blocked, &taken); err != nil {
			return err
		}
		switch {
		case !known || blocked:
			return ErrNoMember
		case taken:
			return ErrSeatTaken
		}
		if err := seatIsFree(ctx, tx, payerID, memberID, payer.Since); err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `INSERT INTO duo_seats (payer_id, member_id) VALUES ($1, $2)`, payerID, memberID)
		return err
	})
}

// Accept takes the seat memberID was invited to.
func (s *Store) Accept(ctx context.Context, memberID, invitationID string, now time.Time) error {
	return s.seatChange(ctx, "accepting an invitation to a plan", func(tx pgx.Tx) error {
		var payerID string
		if err := tx.QueryRow(ctx, `SELECT payer_id FROM duo_seats WHERE id = $1 AND member_id = $2`, invitationID, memberID).Scan(&payerID); errors.Is(err, pgx.ErrNoRows) {
			return ErrNoInvitation
		} else if err != nil {
			return err
		}
		payer, err := lockPayer(ctx, tx, payerID, now)
		if err != nil {
			return err
		}
		if !payer.worksAsDuo() {
			return ErrNoInvitation
		}
		own, err := ownAccess(ctx, tx, memberID, now)
		if err != nil {
			return err
		}
		if own.worksAsDuo() {
			return ErrOwnDuo
		}
		held, err := seatPayer(ctx, tx, memberID)
		if err != nil {
			return err
		}
		if held != "" && held != payerID {
			other, err := ownAccess(ctx, tx, held, now)
			if err != nil {
				return err
			}
			if other.worksAsDuo() {
				return ErrOtherSeat
			}
			// A seat in a plan that has ended is given up for this one.
			if _, err := tx.Exec(ctx,
				`UPDATE duo_seats SET left_at = now() WHERE member_id = $1 AND joined_at IS NOT NULL AND left_at IS NULL`, memberID,
			); err != nil {
				return err
			}
		}
		if err := seatIsFree(ctx, tx, payerID, memberID, payer.Since); err != nil {
			return err
		}
		// Withdrawn while this waited for its turn, it matches nothing.
		tag, err := tx.Exec(ctx,
			`UPDATE duo_seats SET joined_at = coalesce(joined_at, now()) WHERE id = $1 AND left_at IS NULL`, invitationID)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNoInvitation
		}
		return nil
	})
}

// Decline turns an invitation down.
func (s *Store) Decline(ctx context.Context, memberID, invitationID string) error {
	_, err := s.db.Exec(ctx,
		`UPDATE duo_seats SET left_at = now() WHERE id = $1 AND member_id = $2 AND joined_at IS NULL AND left_at IS NULL`,
		invitationID, memberID)
	if err != nil {
		return fmt.Errorf("declining an invitation: %w", err)
	}
	return nil
}

// Leave ends the seat userID holds, or the one in the plan they pay for: a
// payer takes it back, or withdraws the invitation, and a member gives it up.
func (s *Store) Leave(ctx context.Context, userID string) error {
	_, err := s.db.Exec(ctx, `
		UPDATE duo_seats SET left_at = now()
		WHERE left_at IS NULL AND (payer_id = $1 OR (member_id = $1 AND joined_at IS NOT NULL))`, userID)
	if err != nil {
		return fmt.Errorf("ending a seat: %w", err)
	}
	return nil
}

// lockPayer makes changes to a plan's seat take turns with each other and
// with what is sent on it (allowance.Lock holds the same row), and returns
// where the payer stands.
func lockPayer(ctx context.Context, tx pgx.Tx, payerID string, now time.Time) (Access, error) {
	if _, err := tx.Exec(ctx, `SELECT 1 FROM users WHERE id = $1 FOR UPDATE`, payerID); err != nil {
		return Access{}, err
	}
	return ownAccess(ctx, tx, payerID, now)
}

// seatIsFree returns ErrSeatChanged when enough other people have held the
// seat since the month began. Someone coming back is not a change. For a
// member whose account is gone, the day they joined stands in for the day
// they left.
func seatIsFree(ctx context.Context, tx pgx.Tx, payerID, memberID string, since time.Time) error {
	var others int
	if err := tx.QueryRow(ctx, `
		SELECT count(DISTINCT coalesce(member_id, id)) FROM duo_seats
		WHERE payer_id = $1 AND joined_at IS NOT NULL AND member_id IS DISTINCT FROM $2
		  AND coalesce(left_at, CASE WHEN member_id IS NULL THEN joined_at ELSE now() END) > $3`,
		payerID, memberID, since,
	).Scan(&others); err != nil {
		return err
	}
	if others >= seatHolders {
		return ErrSeatChanged
	}
	return nil
}

// seatChange runs fn in a transaction, passing the errors above on as they
// are.
func (s *Store) seatChange(ctx context.Context, doing string, fn func(pgx.Tx) error) error {
	err := pgx.BeginFunc(ctx, s.db, fn)
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == "duo_seats_member" {
		return ErrOtherSeat // two invitations accepted at once
	}
	for _, known := range []error{ErrNoDuo, ErrNoMember, ErrSeatTaken, ErrSeatChanged, ErrNoInvitation, ErrOwnDuo, ErrOtherSeat} {
		if errors.Is(err, known) {
			return known
		}
	}
	if err != nil {
		return fmt.Errorf("%s: %w", doing, err)
	}
	return nil
}

// Duo is where userID stands with Duo plans now.
func (s *Service) Duo(ctx context.Context, userID string) (Duo, error) {
	return s.Store.Duo(ctx, userID, s.now())
}

func (s *Service) Invite(ctx context.Context, payerID, memberID string) error {
	return s.Store.Invite(ctx, payerID, memberID, s.now())
}

func (s *Service) Accept(ctx context.Context, memberID, invitationID string) error {
	return s.Store.Accept(ctx, memberID, invitationID, s.now())
}

func (s *Service) Decline(ctx context.Context, memberID, invitationID string) error {
	return s.Store.Decline(ctx, memberID, invitationID)
}

func (s *Service) Leave(ctx context.Context, userID string) error { return s.Store.Leave(ctx, userID) }
