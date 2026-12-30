package api

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
	"github.com/PelumiWeb/translator-app-go/server/internal/billing"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// fakeBilling answers with access, and with err for a purchase or a
// notification that does not verify.
type fakeBilling struct {
	access    billing.Access
	err       error
	purchases []string // "user signed renewal"
}

func (f *fakeBilling) Access(_ context.Context, userID string) (billing.Access, error) {
	a := f.access
	if a.Payer == "" { // their own, as the store fills it in
		a.Payer, a.Shares = userID, []allowance.Share{{UserID: userID, From: a.Since}}
	}
	return a, nil
}

func (f *fakeBilling) Duo(context.Context, string) (billing.Duo, error) { return billing.Duo{}, nil }
func (f *fakeBilling) Invite(context.Context, string, string) error     { return billing.ErrNoDuo }
func (f *fakeBilling) Accept(context.Context, string, string) error     { return billing.ErrNoInvitation }
func (f *fakeBilling) Decline(context.Context, string, string) error    { return nil }
func (f *fakeBilling) Leave(context.Context, string) error              { return nil }

func (f *fakeBilling) AcceptPurchase(_ context.Context, userID, signed, renewal string) (billing.Access, error) {
	f.purchases = append(f.purchases, userID+" "+signed+" "+renewal)
	a, _ := f.Access(context.Background(), userID)
	return a, f.err
}

func (f *fakeBilling) HandleNotification(_ context.Context, payload string) (billing.Notification, error) {
	if f.err != nil {
		return billing.Notification{}, f.err
	}
	return billing.Notification{Type: "DID_RENEW", UUID: payload}, nil
}

// billedWorld is a rooms world on a server that requires a subscription.
func billedWorld(t *testing.T, access billing.Access) (roomsWorld, *fakeBilling, string) {
	t.Helper()
	w := newRoomsWorld(t, map[string]string{"ada": "en", "rosa": "es"})
	b := &fakeBilling{access: access}
	w.api.Billing, w.api.RequireSubscription = b, true
	w.api.TrialLimits = rooms.Limits{VoiceMS: 10_000, Texts: 2}
	return w, b, w.open(t, "ada", "rosa")
}

func TestWithoutASubscriptionNothingCanBeSent(t *testing.T) {
	for _, state := range []billing.State{billing.StateNone, billing.StateExpired} {
		w, _, room := billedWorld(t, billing.Access{State: state})
		requests := []struct {
			name string
			rec  func() int
		}{
			{"a text", func() int {
				return serve(w.api, jsonRequest(http.MethodPost, "/v1/rooms/"+room+"/messages", w.tokens["ada"], `{"text":"hello"}`)).Code
			}},
			{"a voice note", func() int {
				return serve(w.api, messageRequest(t, "/v1/rooms/"+room+"/messages", w.tokens["ada"], "hello", "2400", wavBytes(200))).Code
			}},
			{"the interpreter's transcription", func() int { return w.do(http.MethodPost, "/v1/jobs", "ada", "").Code }},
			{"the interpreter's speech", func() int { return w.do(http.MethodPost, "/v1/speech", "ada", "").Code }},
		}
		for _, r := range requests {
			if got := r.rec(); got != http.StatusPaymentRequired {
				t.Errorf("%s, %s: status %d, want 402", state, r.name, got)
			}
		}
		if keys := w.api.Messages.(*fakeAudio).keys(); len(keys) != 0 {
			t.Errorf("%s: stored %v, want no recording kept of a refused note", state, keys)
		}
		// Reading and hearing what one is sent needs nothing.
		if rec := w.do(http.MethodGet, "/v1/rooms/"+room+"/messages", "rosa", ""); rec.Code != http.StatusOK {
			t.Errorf("%s, reading: status %d, want 200", state, rec.Code)
		}
	}
}

func TestTheTrialSendsUntilItsCap(t *testing.T) {
	w, _, room := billedWorld(t, billing.Access{
		State: billing.StateTrial, FreeTrial: true, Since: time.Now().Add(-time.Minute), Until: time.Now().Add(7 * 24 * time.Hour), Renews: true,
	})
	w.sendText(t, room, "ada", "one")
	w.sendText(t, room, "ada", "two")
	rec := serve(w.api, jsonRequest(http.MethodPost, "/v1/rooms/"+room+"/messages", w.tokens["ada"], `{"text":"three"}`))
	if rec.Code != http.StatusTooManyRequests || errorCode(rec.Body.Bytes()) != "trial_limit_reached" {
		t.Errorf("past the cap: status %d, body %s; want 429 trial_limit_reached", rec.Code, rec.Body)
	}

	var got subscriptionResponse
	if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	want := usageResponse{Period: "trial", usedResponse: usedResponse{VoiceMSLimit: 10_000, Texts: 2, TextsLimit: 2}}
	if !got.Required || got.State != "trial" || !got.Renews || got.Until == nil || got.Usage == nil || *got.Usage != want {
		t.Errorf("subscription = %+v, usage %+v; want usage %+v", got, got.Usage, want)
	}
}

// The interpreter's speech in the user's voice counts against the trial's
// minutes, with voice notes (ADR 0034, addendum).
func TestTheTrialsMinutesIncludeTheInterpretersSpeech(t *testing.T) {
	w, _, room := billedWorld(t, billing.Access{
		State: billing.StateTrial, FreeTrial: true, Since: time.Now().Add(-time.Minute), Until: time.Now().Add(7 * 24 * time.Hour), Renews: true,
	})
	w.api.Jobs = queue.NewStore(w.db)
	speak := func() *httptest.ResponseRecorder {
		req := speechRequest(t, "es", "hola a todos", wavBytes(10))
		req.Header.Set("Authorization", "Bearer "+w.tokens["ada"])
		return serve(w.api, req)
	}

	if rec := speak(); rec.Code != http.StatusAccepted {
		t.Fatalf("within the minutes: status %d, body %s; want 202", rec.Code, rec.Body)
	}
	// "hola a todos" is 12 characters, counted at 80 ms each until it is
	// made: 960 ms. A note of the rest uses the 10 seconds up.
	if rec := serve(w.api, messageRequest(t, "/v1/rooms/"+room+"/messages", w.tokens["ada"], "hello", "9040", wavBytes(200))); rec.Code != http.StatusCreated {
		t.Fatalf("a note: status %d, body %s", rec.Code, rec.Body)
	}
	audio := w.api.Audio.(*fakeAudio)
	before := len(audio.keys())
	rec := speak()
	if rec.Code != http.StatusTooManyRequests || errorCode(rec.Body.Bytes()) != "trial_limit_reached" {
		t.Errorf("past the minutes: status %d, body %s; want 429 trial_limit_reached", rec.Code, rec.Body)
	}
	if after := len(audio.keys()); after != before {
		t.Errorf("the refused request left its copy of the voice: %d files, want %d", after, before)
	}

	var got subscriptionResponse
	if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	if got.Usage == nil || got.Usage.Period != "trial" || got.Usage.VoiceMS != 10_000 {
		t.Errorf("usage = %+v, want the note and the speech in the trial's minutes", got.Usage)
	}
}

func TestUsageOverTheDayAndWhenNothingCanBeSent(t *testing.T) {
	// A server that takes no purchases still has its daily limits.
	w := newRoomsWorldWithLimits(t, map[string]string{"ada": "en", "rosa": "es"}, rooms.Limits{VoiceMS: 600_000, Texts: 100})
	room := w.open(t, "ada", "rosa")
	w.sendText(t, room, "ada", "hello")
	var got subscriptionResponse
	if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	if want := (usageResponse{Period: "day", usedResponse: usedResponse{VoiceMSLimit: 600_000, Texts: 1, TextsLimit: 100}}); got.Usage == nil || *got.Usage != want {
		t.Errorf("usage = %+v, want %+v", got.Usage, want)
	}

	// Without the trial or a subscription, there is nothing to show but the paywall.
	billed, _, _ := billedWorld(t, billing.Access{State: billing.StateExpired})
	got = subscriptionResponse{}
	if err := json.Unmarshal(billed.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	if got.Usage != nil {
		t.Errorf("usage = %+v, want none", got.Usage)
	}
}

// Subscribers, and those whose renewal failed and is being retried, have the
// month's amount, and a limit for each day within it (ADR 0041).
func TestASubscribersMonth(t *testing.T) {
	for _, state := range []billing.State{billing.StateActive, billing.StateGrace} {
		t.Run(string(state), func(t *testing.T) {
			w, _, room := billedWorld(t, billing.Access{State: state, Since: time.Now().Add(-time.Hour), Until: time.Now().Add(24 * time.Hour)})
			w.api.MonthLimits = rooms.Limits{VoiceMS: 10_000, Texts: 3}
			w.api.SubscriberDayLimits = rooms.Limits{VoiceMS: 6000, Texts: 50}
			w.api.Jobs = queue.NewStore(w.db)
			for _, text := range []string{"one", "two", "three"} { // past the trial's 2
				w.sendText(t, room, "ada", text)
			}
			rec := serve(w.api, jsonRequest(http.MethodPost, "/v1/rooms/"+room+"/messages", w.tokens["ada"], `{"text":"four"}`))
			if rec.Code != http.StatusTooManyRequests || errorCode(rec.Body.Bytes()) != "monthly_limit_reached" {
				t.Errorf("past the month: status %d, body %s; want 429 monthly_limit_reached", rec.Code, rec.Body)
			}
			// A note uses the day's minutes up, for the interpreter too.
			if rec := serve(w.api, messageRequest(t, "/v1/rooms/"+room+"/messages", w.tokens["ada"], "hello", "6000", wavBytes(200))); rec.Code != http.StatusCreated {
				t.Fatalf("a note: status %d, body %s", rec.Code, rec.Body)
			}
			req := speechRequest(t, "es", "hola a todos", wavBytes(10))
			req.Header.Set("Authorization", "Bearer "+w.tokens["ada"])
			if rec := serve(w.api, req); rec.Code != http.StatusTooManyRequests || errorCode(rec.Body.Bytes()) != "voice_limit_reached" {
				t.Errorf("speech past the day: status %d, body %s; want 429 voice_limit_reached", rec.Code, rec.Body)
			}

			var got subscriptionResponse
			if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
				t.Fatal(err)
			}
			if got.Usage == nil || got.Usage.Period != "month" || got.Usage.Day == nil {
				t.Fatalf("usage = %+v, want the month and the day", got.Usage)
			}
			if want := (usedResponse{VoiceMS: 6000, VoiceMSLimit: 10_000, Texts: 3, TextsLimit: 3}); got.Usage.usedResponse != want {
				t.Errorf("month = %+v, want %+v", got.Usage.usedResponse, want)
			}
			if want := (usedResponse{VoiceMS: 6000, VoiceMSLimit: 6000, Texts: 3, TextsLimit: 50}); *got.Usage.Day != want {
				t.Errorf("day = %+v, want %+v", *got.Usage.Day, want)
			}
		})
	}
}

// When the first payment after the free week fails, nothing has been paid:
// the trial's cap goes on through the grace period.
func TestTheTrialsCapHoldsUntilAPaymentGoesThrough(t *testing.T) {
	w, _, room := billedWorld(t, billing.Access{State: billing.StateGrace, FreeTrial: true, Since: time.Now().Add(-time.Hour), Until: time.Now().Add(time.Hour)})
	w.api.MonthLimits = rooms.Limits{VoiceMS: 60_000, Texts: 100}
	w.sendText(t, room, "ada", "one")
	w.sendText(t, room, "ada", "two")
	rec := serve(w.api, jsonRequest(http.MethodPost, "/v1/rooms/"+room+"/messages", w.tokens["ada"], `{"text":"three"}`))
	if rec.Code != http.StatusTooManyRequests || errorCode(rec.Body.Bytes()) != "trial_limit_reached" {
		t.Errorf("status %d, body %s; want 429 trial_limit_reached", rec.Code, rec.Body)
	}
}

func TestTheSubscriptionOfAServerThatTakesNoPurchases(t *testing.T) {
	w := newRoomsWorld(t, map[string]string{"ada": "en"})
	var got subscriptionResponse
	if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	if got.Required || got.State != "none" {
		t.Errorf("subscription = %+v, want not required", got)
	}
	if rec := w.do(http.MethodPost, "/v1/me/subscription/apple", "ada", `{}`); rec.Code != http.StatusNotImplemented {
		t.Errorf("purchase: status %d, want 501", rec.Code)
	}
}

func TestAPurchaseFromThePhone(t *testing.T) {
	tests := []struct {
		name       string
		err        error
		wantStatus int
		wantCode   string
	}{
		{"recorded", nil, http.StatusOK, ""},
		{"not Apple's", billing.ErrInvalid, http.StatusBadRequest, "invalid_purchase"},
		{"another app's", billing.ErrWrongApp, http.StatusBadRequest, "invalid_purchase"},
		{"another user's", billing.ErrNotYours, http.StatusForbidden, "not_your_purchase"},
		{"another account's subscription", billing.ErrOtherAccount, http.StatusConflict, "subscription_in_use"},
		{"the database", errors.New("connection reset"), http.StatusInternalServerError, "internal"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w, b, _ := billedWorld(t, billing.Access{State: billing.StateActive, Until: time.Now().Add(time.Hour)})
			b.err = tt.err
			rec := w.do(http.MethodPost, "/v1/me/subscription/apple", "ada", `{"signed_transaction":"tx","signed_renewal_info":"ri"}`)
			if rec.Code != tt.wantStatus || (tt.wantCode != "" && errorCode(rec.Body.Bytes()) != tt.wantCode) {
				t.Errorf("status %d, body %s; want %d %s", rec.Code, rec.Body, tt.wantStatus, tt.wantCode)
			}
			if len(b.purchases) != 1 || !strings.HasSuffix(b.purchases[0], " tx ri") {
				t.Errorf("purchases = %v", b.purchases)
			}
		})
	}
}

func TestAnAppStoreNotification(t *testing.T) {
	tests := []struct {
		name       string
		err        error
		wantStatus int
	}{
		{"applied", nil, http.StatusOK},
		{"not Apple's", billing.ErrInvalid, http.StatusBadRequest},
		{"failed to apply, so Apple sends it again", errors.New("connection reset"), http.StatusInternalServerError},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w, b, _ := billedWorld(t, billing.Access{})
			b.err = tt.err
			// No sign-in: Apple sends it.
			rec := send(w.api, http.MethodPost, "/v1/billing/apple/notifications", "", `{"signedPayload":"payload"}`)
			if rec.Code != tt.wantStatus {
				t.Errorf("status %d, body %s; want %d", rec.Code, rec.Body, tt.wantStatus)
			}
		})
	}
}

// Someone new sends with nothing bought, until the cap or the week's end
// (ADR 0044).
func TestAFreeWeekWithNothingBought(t *testing.T) {
	w := newRoomsWorld(t, map[string]string{"ada": "en", "rosa": "es"})
	w.api.Billing = &billing.Service{Store: billing.NewStore(w.db)}
	w.api.TrialLimits = rooms.Limits{VoiceMS: 600_000, Texts: 2}
	room := w.open(t, "ada", "rosa")
	standing := func() (got subscriptionResponse) {
		t.Helper()
		if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", "ada", "").Body.Bytes(), &got); err != nil {
			t.Fatal(err)
		}
		return got
	}
	send := func() (int, string) {
		rec := serve(w.api, jsonRequest(http.MethodPost, "/v1/rooms/"+room+"/messages", w.tokens["ada"], `{"text":"hello"}`))
		return rec.Code, rec.Body.String()
	}

	if got := standing(); got.Required || got.State != "none" || got.Until != nil {
		t.Errorf("while everyone may send: %+v, want nothing said of a free week", got)
	}

	w.api.RequireSubscription = true
	for i := range 2 {
		if status, body := send(); status != http.StatusCreated {
			t.Fatalf("message %d: status %d, body %s; want 201", i+1, status, body)
		}
	}
	if status, body := send(); status != http.StatusTooManyRequests || !strings.Contains(body, "trial_limit_reached") {
		t.Errorf("past the cap: status %d, body %s; want 429 trial_limit_reached", status, body)
	}
	got := standing()
	if want := (usageResponse{Period: "trial", usedResponse: usedResponse{VoiceMSLimit: 600_000, Texts: 2, TextsLimit: 2}}); got.Usage == nil || *got.Usage != want {
		t.Errorf("usage = %+v, want %+v", got.Usage, want)
	}
	if got.State != "trial" || got.Until == nil || got.Renews || got.Plan != "" {
		t.Errorf("subscription = %+v, want the free week, of no plan", got)
	}

	if _, err := w.db.Exec(context.Background(), `UPDATE users SET free_week_started_at = now() - interval '8 days'`); err != nil {
		t.Fatal(err)
	}
	if status, body := send(); status != http.StatusPaymentRequired {
		t.Errorf("after the week: status %d, body %s; want 402", status, body)
	}
}
