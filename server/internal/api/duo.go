package api

import (
	"errors"
	"net/http"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/billing"
)

// The Duo plan's second seat (ADR 0043).

type duoPersonResponse struct {
	ID          string `json:"id"`
	DisplayName string `json:"display_name"`
	Handle      string `json:"handle"`
}

type duoInvitationResponse struct {
	ID        string            `json:"id"`
	From      duoPersonResponse `json:"from"`
	InvitedAt time.Time         `json:"invited_at"`
}

type duoResponse struct {
	// Role is "payer", "member", or empty for someone with no Duo plan.
	Role string `json:"role,omitempty"`
	// With is the other person, and Joined says that they have accepted.
	With   *duoPersonResponse `json:"with,omitempty"`
	Joined bool               `json:"joined"`
	// PaysToo says that a member's own subscription still renews.
	PaysToo     bool                    `json:"pays_too"`
	Invitations []duoInvitationResponse `json:"invitations"`
}

func duoPerson(p billing.Person) duoPersonResponse {
	return duoPersonResponse{ID: p.ID, DisplayName: p.DisplayName, Handle: p.Handle}
}

type userHandler = func(w http.ResponseWriter, r *http.Request, user accounts.User, token string)

// duo refuses the seat's requests on a server that takes no purchases.
func (a *API) duo(next userHandler) userHandler {
	return func(w http.ResponseWriter, r *http.Request, user accounts.User, token string) {
		if a.Billing == nil {
			writeError(w, http.StatusNotImplemented, "billing_not_configured", "this server does not take purchases")
			return
		}
		next(w, r, user, token)
	}
}

// handleGetDuo says who shares a Duo plan with the user, and who has invited
// them to one.
func (a *API) handleGetDuo(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	a.writeDuo(w, r, user, http.StatusOK)
}

func (a *API) writeDuo(w http.ResponseWriter, r *http.Request, user accounts.User, status int) {
	d, err := a.Billing.Duo(r.Context(), user.ID)
	if err != nil {
		a.duoFailed(w, user, err)
		return
	}
	response := duoResponse{Joined: d.Joined, PaysToo: d.PaysToo, Invitations: []duoInvitationResponse{}}
	switch {
	case d.Payer:
		response.Role = "payer"
	case d.Member:
		response.Role = "member"
	}
	if d.With != nil {
		with := duoPerson(*d.With)
		response.With = &with
	}
	for _, i := range d.Invitations {
		response.Invitations = append(response.Invitations, duoInvitationResponse{ID: i.ID, From: duoPerson(i.From), InvitedAt: i.InvitedAt})
	}
	writeJSON(w, status, response)
}

// handleInviteToDuo invites the person with "handle" to the second seat of
// the user's Duo plan.
func (a *API) handleInviteToDuo(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	var body struct {
		Handle string `json:"handle"`
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	person, ok := a.findUser(w, r, body.Handle)
	if !ok {
		return
	}
	if person.ID == user.ID {
		writeError(w, http.StatusBadRequest, "cannot_invite_self", "that is your own ID")
		return
	}
	if err := a.Billing.Invite(r.Context(), user.ID, person.ID); err != nil {
		a.duoFailed(w, user, err)
		return
	}
	a.writeDuo(w, r, user, http.StatusCreated)
}

// handleLeaveDuo ends the seat, whichever of the two asks: the payer takes it
// back or withdraws the invitation, the member gives it up. Ending one that
// is not there is not an error.
func (a *API) handleLeaveDuo(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	if err := a.Billing.Leave(r.Context(), user.ID); err != nil {
		a.duoFailed(w, user, err)
		return
	}
	a.writeDuo(w, r, user, http.StatusOK)
}

func (a *API) handleAcceptDuo(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	id, ok := pathID(w, r, "invitation_not_found", "that invitation is no longer open")
	if !ok {
		return
	}
	if err := a.Billing.Accept(r.Context(), user.ID, id); err != nil {
		a.duoFailed(w, user, err)
		return
	}
	a.writeDuo(w, r, user, http.StatusOK)
}

func (a *API) handleDeclineDuo(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	id, ok := pathID(w, r, "invitation_not_found", "that invitation is no longer open")
	if !ok {
		return
	}
	if err := a.Billing.Decline(r.Context(), user.ID, id); err != nil {
		a.duoFailed(w, user, err)
		return
	}
	a.writeDuo(w, r, user, http.StatusOK)
}

func (a *API) duoFailed(w http.ResponseWriter, user accounts.User, err error) {
	switch {
	case errors.Is(err, billing.ErrNoDuo):
		writeError(w, http.StatusPaymentRequired, "duo_required", "sharing needs the Duo plan")
	case errors.Is(err, billing.ErrNoMember):
		// The answer for an ID nobody has: they are not told of a block.
		writeError(w, http.StatusNotFound, "user_not_found", "no one has that ID")
	case errors.Is(err, billing.ErrSeatTaken):
		writeError(w, http.StatusConflict, "seat_taken", "someone is already in the plan, or invited to it")
	case errors.Is(err, billing.ErrSeatChanged):
		writeError(w, http.StatusConflict, "seat_changed", "the second person can change once a month")
	case errors.Is(err, billing.ErrNoInvitation):
		writeError(w, http.StatusNotFound, "invitation_not_found", "that invitation is no longer open")
	case errors.Is(err, billing.ErrOwnDuo):
		writeError(w, http.StatusConflict, "own_duo", "you have a Duo plan of your own")
	case errors.Is(err, billing.ErrOtherSeat):
		writeError(w, http.StatusConflict, "in_another_duo", "you are in another Duo plan")
	default:
		a.Logger.Error("changing a Duo plan", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not do that just now")
	}
}
