package api

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
	"github.com/PelumiWeb/translator-app-go/server/internal/billing"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// Paying for Shinar (milestone 21, ADR 0034).

// Billing is what the handlers need to know who has paid.
type Billing interface {
	Access(ctx context.Context, userID string) (billing.Access, error)
	AcceptPurchase(ctx context.Context, userID, signedTransaction, signedRenewalInfo string) (billing.Access, error)
	HandleNotification(ctx context.Context, signedPayload string) (billing.Notification, error)

	Duo(ctx context.Context, userID string) (billing.Duo, error)
	Invite(ctx context.Context, payerID, memberID string) error
	Accept(ctx context.Context, memberID, invitationID string) error
	Decline(ctx context.Context, memberID, invitationID string) error
	Leave(ctx context.Context, userID string) error
}

type subscriptionResponse struct {
	// Required is false while the server lets everyone send (BILLING off):
	// the phone then shows no paywall.
	Required bool       `json:"required"`
	State    string     `json:"state"`
	Until    *time.Time `json:"until,omitempty"`
	Renews   bool       `json:"renews"`
	// Plan is "solo" or "duo", while they may send. Guest says that someone
	// else pays for it: until and renews are then left out, since they are
	// the payer's business.
	Plan  string         `json:"plan,omitempty"`
	Guest bool           `json:"guest,omitempty"`
	Usage *usageResponse `json:"usage,omitempty"`
}

// usageResponse is how much of their limits the user has used, for the phone
// to show. Absent when they may not send at all, and when there are no
// limits. A limit of 0 means there is none of that kind.
type usageResponse struct {
	// Period is "trial" or "month", counted from when it began, where the
	// interpreter's speech counts with voice notes; or "day", the last 24
	// hours, voice notes alone, on a server that needs no subscription.
	Period string `json:"period"`
	usedResponse
	// Day is a subscriber's last 24 hours, beside their month (ADR 0041).
	Day *usedResponse `json:"day,omitempty"`
}

type usedResponse struct {
	VoiceMS      int `json:"voice_ms"`
	VoiceMSLimit int `json:"voice_ms_limit"`
	Texts        int `json:"texts"`
	TextsLimit   int `json:"texts_limit"`
}

func usedJSON(u rooms.Used) usedResponse {
	return usedResponse{VoiceMS: u.VoiceMS, VoiceMSLimit: u.Limit.VoiceMS, Texts: u.Texts, TextsLimit: u.Limit.Texts}
}

func usageJSON(u rooms.Usage, a *allowance.Allowance) *usageResponse {
	switch {
	case u.Period == nil && u.Day.Limit == (rooms.Limits{}):
		return nil
	case u.Period == nil:
		return &usageResponse{Period: "day", usedResponse: usedJSON(*u.Day)}
	}
	response := &usageResponse{Period: "month", usedResponse: usedJSON(*u.Period)}
	if a.Trial {
		response.Period = "trial"
	}
	if u.Day != nil {
		day := usedJSON(*u.Day)
		response.Day = &day
	}
	return response
}

// handleGetSubscription says where the user stands: none, trial, active,
// grace or expired, until when, and how much of their limits they have used.
func (a *API) handleGetSubscription(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	access := billing.Access{State: billing.StateNone}
	if a.Billing != nil {
		var err error
		if access, err = a.Billing.Access(r.Context(), user.ID); err != nil {
			a.Logger.Error("reading access", "user_id", user.ID, "error", err)
			writeError(w, http.StatusInternalServerError, "internal", "could not read the subscription")
			return
		}
	}
	a.writeSubscription(w, r, user, access)
}

// handleApplePurchase takes a purchase from the phone: the "signed_transaction"
// StoreKit gave it, after buying, restoring or opening the app, and its
// "signed_renewal_info" when it has one. Both are checked against Apple's
// signature before anything in them is believed.
func (a *API) handleApplePurchase(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	if a.Billing == nil {
		writeError(w, http.StatusNotImplemented, "billing_not_configured", "this server does not take purchases")
		return
	}
	var body struct {
		SignedTransaction string `json:"signed_transaction"`
		SignedRenewalInfo string `json:"signed_renewal_info"`
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	access, err := a.Billing.AcceptPurchase(r.Context(), user.ID, body.SignedTransaction, body.SignedRenewalInfo)
	switch {
	case errors.Is(err, billing.ErrInvalid), errors.Is(err, billing.ErrWrongApp):
		a.Logger.Warn("a purchase that did not verify", "user_id", user.ID, "error", err)
		writeError(w, http.StatusBadRequest, "invalid_purchase", "that purchase could not be checked with Apple")
		return
	case errors.Is(err, billing.ErrNotYours):
		writeError(w, http.StatusForbidden, "not_your_purchase", "that purchase was made for another account")
		return
	case errors.Is(err, billing.ErrOtherAccount):
		writeError(w, http.StatusConflict, "subscription_in_use", "this subscription belongs to another Shinar account")
		return
	case err != nil:
		a.Logger.Error("recording a purchase", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not record the purchase")
		return
	}
	a.Logger.Info("purchase recorded", "user_id", user.ID, "state", access.State)
	a.writeSubscription(w, r, user, access)
}

// handleAppleNotification takes one of the App Store's server notifications
// (version 2), sent by Apple with no sign-in: its signature is its proof. A
// payload that does not verify is answered 400; anything else that goes wrong,
// 500, which Apple sends again later.
func (a *API) handleAppleNotification(w http.ResponseWriter, r *http.Request) {
	if a.Billing == nil {
		writeError(w, http.StatusNotImplemented, "billing_not_configured", "this server does not take purchases")
		return
	}
	var body struct {
		SignedPayload string `json:"signedPayload"` // Apple's name for it, in Apple's case
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	n, err := a.Billing.HandleNotification(r.Context(), body.SignedPayload)
	switch {
	case errors.Is(err, billing.ErrInvalid), errors.Is(err, billing.ErrWrongApp):
		a.Logger.Warn("an App Store notification that did not verify", "error", err)
		writeError(w, http.StatusBadRequest, "invalid_notification", "the notification could not be checked")
		return
	case err != nil:
		a.Logger.Error("applying an App Store notification", "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not apply the notification")
		return
	}
	a.Logger.Info("App Store notification", "type", n.Type, "subtype", n.Subtype, "id", n.UUID, "environment", n.Data.Environment)
	writeJSON(w, http.StatusOK, struct{}{})
}

func (a *API) writeSubscription(w http.ResponseWriter, r *http.Request, user accounts.User, access billing.Access) {
	if !a.RequireSubscription && access.Plan == "" && access.CanSend() {
		// While everyone may send, there is no free week to speak of.
		access = billing.Access{State: billing.StateNone, Payer: user.ID}
	}
	response := subscriptionResponse{Required: a.RequireSubscription, State: string(access.State), Renews: access.Renews}
	if !access.Until.IsZero() {
		response.Until = &access.Until
	}
	if access.CanSend() {
		response.Plan = string(access.Plan)
	}
	if access.CanSend() && access.Payer != user.ID {
		response.Guest, response.Until, response.Renews = true, nil, false
	}
	// Someone who may not send has no limits to show: the paywall is the answer.
	if !a.RequireSubscription || access.CanSend() {
		allowed := a.allowance(user, access)
		usage, err := a.Rooms.Usage(r.Context(), user.ID, allowed)
		if err != nil {
			a.Logger.Error("adding up usage", "user_id", user.ID, "error", err)
			writeError(w, http.StatusInternalServerError, "internal", "could not read the subscription")
			return
		}
		response.Usage = usageJSON(usage, allowed)
	}
	writeJSON(w, http.StatusOK, response)
}

// allowance is what the user may send when the server requires a
// subscription and they have one: the free trial's cap, or the month's
// amount with a limit for each day. Otherwise nil, and the server's daily
// limits hold.
func (a *API) allowance(user accounts.User, access billing.Access) *allowance.Allowance {
	if !a.RequireSubscription || !access.CanSend() {
		return nil
	}
	allowed := &allowance.Allowance{
		UserID: user.ID, Payer: access.Payer, Shares: access.Shares, Since: access.Since,
	}
	// Not the state: when the first payment after the trial fails, they are
	// in the grace period, having paid for no month yet.
	switch {
	case access.FreeTrial: // one cap, on a Duo plan's trial too
		allowed.Trial, allowed.Period = true, a.TrialLimits
	case access.Plan == billing.PlanDuo:
		allowed.Period, allowed.Day = a.DuoMonthLimits, a.SubscriberDayLimits
	default:
		allowed.Period, allowed.Day = a.MonthLimits, a.SubscriberDayLimits
	}
	return allowed
}

// mayUse answers the request itself when the user may not send, because the
// server requires a subscription and they have none, and reports whether
// they may. With a subscription it returns what they may send, for the
// stores to count against.
func (a *API) mayUse(w http.ResponseWriter, r *http.Request, user accounts.User) (allowed *allowance.Allowance, ok bool) {
	if !a.RequireSubscription {
		return nil, true
	}
	access, err := a.Billing.Access(r.Context(), user.ID)
	if err != nil {
		a.Logger.Error("reading access", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not check the subscription")
		return nil, false
	}
	if !access.CanSend() {
		// 402, which the phones do not retry: the answer is the paywall.
		writeError(w, http.StatusPaymentRequired, "subscription_required", "the free week is over: subscribe to send")
		return nil, false
	}
	return a.allowance(user, access), true
}
