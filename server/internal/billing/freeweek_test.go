package billing

import (
	"context"
	"testing"
	"time"
)

func TestTheFreeWeekNeedsNoPurchase(t *testing.T) {
	w := newBillingWorld(t)
	ada := w.signsUp(t, "ada")
	now := time.Now()

	got := w.access(t, ada, now)
	if got.State != StateTrial || !got.CanSend() || !got.FreeTrial || got.Renews || got.Plan != "" || got.Payer != ada {
		t.Errorf("just signed up: %+v, want the free week", got)
	}
	if left := got.Until.Sub(now); left < FreeWeek-time.Minute || left > FreeWeek+time.Minute {
		t.Errorf("it ends in %v, want 7 days", left)
	}
	if len(got.Shares) != 1 || got.Shares[0].UserID != ada || !got.Shares[0].From.Equal(got.Since) {
		t.Errorf("what counts against it: %+v, want ada's own use, from its start", got.Shares)
	}
	if got := w.access(t, ada, now.Add(FreeWeek+time.Minute)); got.State != StateNone || got.CanSend() {
		t.Errorf("a week later: %+v, want none", got)
	}
}

func TestSubscribingInTheFreeWeekStartsThePlanAtOnce(t *testing.T) {
	w := newBillingWorld(t)
	ada := w.signsUp(t, "ada")
	now := time.Now()
	bought := period("t1", now.Add(-time.Minute), 30*day, false)
	if err := w.store.Record(context.Background(), ada, bought, nil); err != nil {
		t.Fatal(err)
	}
	if got := w.access(t, ada, now); got.State != StateActive || got.Plan != PlanSolo || got.FreeTrial {
		t.Errorf("subscribed on the first day: %+v, want the paid month", got)
	}

	// Refunded the same day, they are back in what is left of the week.
	bought.RevocationDate = Millis(now.UnixMilli())
	if err := w.store.Record(context.Background(), ada, bought, nil); err != nil {
		t.Fatal(err)
	}
	if got := w.access(t, ada, now); got.State != StateTrial || got.Plan != "" {
		t.Errorf("refunded: %+v, want the free week", got)
	}
}

func TestASecondAccountBringsNoSecondFreeWeek(t *testing.T) {
	w := newBillingWorld(t)
	if err := w.accounts.DeleteUser(context.Background(), w.signsUp(t, "ada")); err != nil {
		t.Fatal(err)
	}
	if got := w.access(t, w.signsUp(t, "ada"), time.Now()); got.State != StateNone {
		t.Errorf("signed up again with the same Apple account: %+v, want none", got)
	}
	if got := w.access(t, w.signsUp(t, "bola"), time.Now()); got.State != StateTrial {
		t.Errorf("someone else: %+v, want the free week", got)
	}
}

func TestASeatComesBeforeTheFreeWeek(t *testing.T) {
	w := newDuoWorld(t)
	ada, bola := w.user(t, "ada"), w.signsUp(t, "bola")
	w.pays(t, ada, ProductDuo, time.Hour)
	if err := w.joins(t, ada, bola); err != nil {
		t.Fatal(err)
	}
	if got := w.access(t, bola, time.Now()); got.State != StateActive || got.Payer != ada {
		t.Errorf("with a seat: %+v, want ada's plan", got)
	}
	w.leave(t, bola)
	if got := w.access(t, bola, time.Now()); got.State != StateTrial || got.Payer != bola {
		t.Errorf("after leaving: %+v, want what is left of the free week", got)
	}
}
