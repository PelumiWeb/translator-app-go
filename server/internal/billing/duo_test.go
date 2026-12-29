package billing

import (
	"context"
	"errors"
	"testing"
	"time"
)

// duoWorld is a billing world with the clock at now: seats are stamped with
// the database's clock, so the periods are laid around the real time.
type duoWorld struct {
	billingWorld
	now time.Time
}

func newDuoWorld(t *testing.T) duoWorld {
	return duoWorld{billingWorld: newBillingWorld(t), now: time.Now()}
}

// pays gives userID a paid month of product, that began ago, and returns it.
func (w duoWorld) pays(t *testing.T, userID, product string, ago time.Duration) Transaction {
	t.Helper()
	tr := period(userID+product, w.now.Add(-ago), 30*day, false)
	tr.OriginalTransactionID, tr.ProductID = "orig-"+userID, product
	w.record(t, userID, tr)
	return tr
}

func (w duoWorld) record(t *testing.T, userID string, tr Transaction) {
	t.Helper()
	r := renewal(tr.PurchaseDate.Time(), true)
	r.OriginalTransactionID = tr.OriginalTransactionID
	if err := w.store.Record(context.Background(), userID, tr, r); err != nil {
		t.Fatal(err)
	}
}

func (w duoWorld) duo(t *testing.T, userID string) Duo {
	t.Helper()
	d, err := w.store.Duo(context.Background(), userID, w.now)
	if err != nil {
		t.Fatal(err)
	}
	return d
}

func (w duoWorld) invite(payer, member string) error {
	return w.store.Invite(context.Background(), payer, member, w.now)
}

// joins invites member and accepts for them.
func (w duoWorld) joins(t *testing.T, payer, member string) error {
	t.Helper()
	if err := w.invite(payer, member); err != nil {
		return err
	}
	for _, i := range w.duo(t, member).Invitations {
		if i.From.ID == payer {
			return w.store.Accept(context.Background(), member, i.ID, w.now)
		}
	}
	t.Fatal("the invitation is not there")
	return nil
}

func (w duoWorld) leave(t *testing.T, userID string) {
	t.Helper()
	if err := w.store.Leave(context.Background(), userID); err != nil {
		t.Fatal(err)
	}
}

func want(t *testing.T, doing string, got, wanted error) {
	t.Helper()
	if !errors.Is(got, wanted) {
		t.Errorf("%s: %v, want %v", doing, got, wanted)
	}
}

func TestOnePurchaseLetsTwoSend(t *testing.T) {
	w := newDuoWorld(t)
	ada, rosa := w.user(t, "ada"), w.user(t, "rosa")
	month := w.pays(t, ada, ProductDuo, 3*day)

	want(t, "inviting", w.invite(ada, rosa), nil)
	if w.access(t, rosa, w.now).CanSend() {
		t.Error("an invitation alone lets rosa send")
	}
	if d := w.duo(t, ada); !d.Payer || d.Joined || d.With == nil || d.With.ID != rosa {
		t.Errorf("ada, while she waits: %+v", d)
	}
	invitations := w.duo(t, rosa).Invitations
	if len(invitations) != 1 || invitations[0].From.ID != ada {
		t.Fatalf("rosa's invitations = %+v", invitations)
	}
	want(t, "someone else accepting", w.store.Accept(context.Background(), w.user(t, "eve"), invitations[0].ID, w.now), ErrNoInvitation)
	want(t, "accepting", w.store.Accept(context.Background(), rosa, invitations[0].ID, w.now), nil)

	for name, who := range map[string]string{"ada": ada, "rosa": rosa} {
		a := w.access(t, who, w.now)
		if a.State != StateActive || a.Plan != PlanDuo || a.Payer != ada || len(a.Shares) != 2 || !a.Since.Equal(month.PurchaseDate.Time()) {
			t.Errorf("%s: %+v", name, a)
		}
	}
	// Her use counts from when she joined, not from the month's start.
	if s := w.access(t, ada, w.now).Shares[1]; s.UserID != rosa || s.From.Before(w.now.Add(-time.Minute)) || !s.Until.IsZero() {
		t.Errorf("rosa's share = %+v", s)
	}

	// Refunded, it ends for both.
	month.RevocationDate = Millis(w.now.UnixMilli())
	w.record(t, ada, month)
	if w.access(t, ada, w.now).CanSend() || w.access(t, rosa, w.now).CanSend() {
		t.Error("after a refund someone can still send")
	}
	if d := w.duo(t, rosa); d.Member {
		t.Errorf("after a refund rosa = %+v", d)
	}
}

func TestTheGracePeriodIsForBoth(t *testing.T) {
	w := newDuoWorld(t)
	ada, rosa := w.user(t, "ada"), w.user(t, "rosa")
	month := w.pays(t, ada, ProductDuo, 3*day)
	want(t, "joining", w.joins(t, ada, rosa), nil)

	r := renewal(w.now, true)
	r.OriginalTransactionID, r.IsInBillingRetryPeriod = month.OriginalTransactionID, true
	r.GracePeriodExpiresDate = Millis(month.ExpiresDate.Time().Add(16 * day).UnixMilli())
	if err := w.store.Record(context.Background(), "", month, r); err != nil {
		t.Fatal(err)
	}
	after := month.ExpiresDate.Time()
	if a := w.access(t, rosa, after.Add(day)); a.State != StateGrace {
		t.Errorf("rosa in the grace period: %+v", a)
	}
	if a := w.access(t, rosa, after.Add(17*day)); a.CanSend() {
		t.Errorf("rosa after it: %+v", a)
	}
}

func TestUpgradingAndDowngrading(t *testing.T) {
	w := newDuoWorld(t)
	ada, rosa := w.user(t, "ada"), w.user(t, "rosa")
	solo := w.pays(t, ada, "com.pelumi.shinar.monthly", 10*day)
	want(t, "inviting on Solo", w.invite(ada, rosa), ErrNoDuo)

	// Apple starts an upgrade at once, as the same subscription.
	duo := period("up", w.now.Add(-time.Hour), 30*day, false)
	duo.OriginalTransactionID, duo.ProductID = solo.OriginalTransactionID, ProductDuo
	w.record(t, ada, duo)
	want(t, "joining after the upgrade", w.joins(t, ada, rosa), nil)

	// A downgrade starts at the renewal: rosa can send until then.
	back := period("down", duo.ExpiresDate.Time(), 30*day, false)
	back.OriginalTransactionID = solo.OriginalTransactionID
	if a := w.access(t, rosa, w.now); !a.CanSend() {
		t.Errorf("rosa before the downgrade: %+v", a)
	}
	w.record(t, ada, back)
	later := back.PurchaseDate.Time().Add(day)
	if a := w.access(t, rosa, later); a.CanSend() {
		t.Errorf("rosa on ada's Solo: %+v", a)
	}
	if a := w.access(t, ada, later); a.Plan != PlanSolo || len(a.Shares) != 1 {
		t.Errorf("ada back on Solo: %+v", a)
	}
}

func TestTheSeatChangesHandsOnceAMonth(t *testing.T) {
	w := newDuoWorld(t)
	ada, rosa, bola, chidi := w.user(t, "ada"), w.user(t, "rosa"), w.user(t, "bola"), w.user(t, "chidi")
	w.pays(t, ada, ProductDuo, 3*day)

	want(t, "rosa joining", w.joins(t, ada, rosa), nil)
	want(t, "a third person", w.invite(ada, bola), ErrSeatTaken)
	w.leave(t, rosa)
	if w.access(t, rosa, w.now).CanSend() {
		t.Error("rosa can send after leaving")
	}
	// What she used still counts: a new person brings no new minutes.
	if s := w.access(t, ada, w.now).Shares; len(s) != 2 || s[1].Until.IsZero() {
		t.Errorf("shares after rosa left = %+v", s)
	}
	want(t, "bola joining", w.joins(t, ada, bola), nil)
	w.leave(t, ada) // the payer takes the seat back
	want(t, "chidi, the second change", w.invite(ada, chidi), ErrSeatChanged)
	want(t, "rosa coming back", w.joins(t, ada, rosa), nil)
	w.leave(t, ada)

	// Deleting an account does not free the change it used.
	if err := w.accounts.DeleteUser(context.Background(), bola); err != nil {
		t.Fatal(err)
	}
	want(t, "chidi, once bola is gone", w.invite(ada, chidi), ErrSeatChanged)

	// The next month starts afresh.
	if _, err := w.store.db.Exec(context.Background(),
		`UPDATE duo_seats SET joined_at = joined_at - interval '9 days', left_at = left_at - interval '9 days'`); err != nil {
		t.Fatal(err)
	}
	want(t, "chidi, the next month", w.joins(t, ada, chidi), nil)
}

func TestWhoCanTakeASeat(t *testing.T) {
	w := newDuoWorld(t)
	ada, rosa, bola := w.user(t, "ada"), w.user(t, "rosa"), w.user(t, "bola")
	w.pays(t, ada, ProductDuo, 3*day)
	w.pays(t, bola, ProductDuo, 3*day)

	want(t, "inviting oneself", w.invite(ada, ada), ErrNoMember)
	want(t, "inviting nobody", w.invite(ada, "00000000-0000-4000-8000-000000000009"), ErrNoMember)
	want(t, "someone who pays for Duo", w.joins(t, ada, bola), ErrOwnDuo)
	w.leave(t, ada)

	// Someone with Solo may, and is told that they pay twice.
	w.pays(t, rosa, "com.pelumi.shinar.monthly", day)
	want(t, "someone with Solo", w.joins(t, ada, rosa), nil)
	if d := w.duo(t, rosa); !d.Member || !d.PaysToo || d.With == nil || d.With.ID != ada {
		t.Errorf("rosa = %+v", d)
	}
	if a := w.access(t, rosa, w.now); a.Plan != PlanDuo || a.Payer != ada {
		t.Errorf("rosa's access = %+v, want the seat's", a)
	}
	want(t, "a second seat", w.joins(t, bola, rosa), ErrOtherSeat)

	// Buying a Duo plan gives up the seat.
	up := period("own", w.now.Add(-time.Minute), 30*day, false)
	up.OriginalTransactionID, up.ProductID = "orig-"+rosa, ProductDuo
	w.record(t, rosa, up)
	if d := w.duo(t, ada); d.With != nil {
		t.Errorf("ada's seat after rosa bought her own = %+v", d.With)
	}
}

func TestAnInvitationCanBeTurnedDownOrWithdrawn(t *testing.T) {
	w := newDuoWorld(t)
	ctx := context.Background()
	ada, rosa := w.user(t, "ada"), w.user(t, "rosa")
	w.pays(t, ada, ProductDuo, 3*day)
	for _, how := range []string{"declined", "withdrawn"} {
		want(t, "inviting", w.invite(ada, rosa), nil)
		id := w.duo(t, rosa).Invitations[0].ID
		if how == "declined" {
			if err := w.store.Decline(ctx, rosa, id); err != nil {
				t.Fatal(err)
			}
		} else {
			w.leave(t, ada)
		}
		if d := w.duo(t, ada); d.With != nil || len(w.duo(t, rosa).Invitations) != 0 {
			t.Errorf("%s, and it is still there: %+v", how, d)
		}
		want(t, "accepting once "+how, w.store.Accept(ctx, rosa, id, w.now), ErrNoInvitation)
	}
}
