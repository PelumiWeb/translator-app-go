package api

import (
	"context"
	"crypto/rand"
	"errors"
	"net/http"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/links"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// Listening links (ADR 0042): the interpreter's speech in a person's own
// voice, on a page of the website for someone who has no account.

// LinkStore is what the handlers need from the links store.
type LinkStore interface {
	Create(ctx context.Context, n links.New) (link links.Link, token string, err error)
	Working(ctx context.Context, senderID string) ([]links.Link, error)
	Open(ctx context.Context, token string) (links.Heard, error)
	Stop(ctx context.Context, senderID, linkID string) (audioKey string, err error)
	StopAll(ctx context.Context, senderID string) (audioKeys []string, err error)
}

type linkResponse struct {
	ID        string    `json:"id"`
	Token     string    `json:"token,omitempty"` // only when it is made: it is not kept
	Lang      string    `json:"lang"`
	Text      string    `json:"text"`
	CreatedAt time.Time `json:"created_at"`
	ExpiresAt time.Time `json:"expires_at"`
}

func linkJSON(l links.Link, token string) linkResponse {
	return linkResponse{ID: l.ID, Token: token, Lang: l.Lang, Text: l.Text, CreatedAt: l.CreatedAt, ExpiresAt: l.ExpiresAt}
}

// handleCreateLink makes a link of a finished speech job, "job_id". The words
// are the server's own record of what was spoken, not the phone's, so that
// nobody can put other words beside a voice; and only the person who asked
// for the speech, made in their kept voice, can make one.
func (a *API) handleCreateLink(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	if _, ok := a.mayUse(w, r, user); !ok {
		return
	}
	var body struct {
		JobID string `json:"job_id"`
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	if !uuidPattern.MatchString(body.JobID) {
		writeError(w, http.StatusNotFound, "speech_not_found", "no such speech to share")
		return
	}
	speech, err := a.Jobs.ShareableSpeech(r.Context(), body.JobID, user.ID)
	switch {
	case errors.Is(err, queue.ErrJobNotFound):
		// The same for someone else's, for another voice's, and for one whose
		// audio has expired.
		writeError(w, http.StatusNotFound, "speech_not_found", "no such speech to share")
		return
	case err != nil:
		a.Logger.Error("reading speech to share", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not make the link")
		return
	}

	key, err := copyAudio(r.Context(), a.Audio, speech.AudioKey, a.LinkAudio)
	if err != nil {
		a.Logger.Error("copying speech for a link", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not make the link")
		return
	}
	link, token, err := a.Links.Create(r.Context(), links.New{SenderID: user.ID, Lang: speech.Lang, Text: speech.Text, AudioKey: key})
	if err != nil {
		a.deleteLinkAudio(r.Context(), key)
	}
	switch {
	case errors.Is(err, links.ErrLimit):
		writeError(w, http.StatusTooManyRequests, "link_limit_reached", "you have made as many links as one day allows")
		return
	case err != nil:
		a.Logger.Error("making a link", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not make the link")
		return
	}
	a.Logger.Info("listening link made", "link_id", link.ID, "lang", link.Lang)
	writeJSON(w, http.StatusCreated, linkJSON(link, token))
}

// handleListLinks lists the user's links that still work, the newest first.
func (a *API) handleListLinks(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	found, err := a.Links.Working(r.Context(), user.ID)
	if err != nil {
		a.Logger.Error("listing links", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not list your links")
		return
	}
	response := struct {
		Links []linkResponse `json:"links"`
	}{Links: []linkResponse{}}
	for _, l := range found {
		response.Links = append(response.Links, linkJSON(l, ""))
	}
	writeJSON(w, http.StatusOK, response)
}

// handleStopLink stops one of the user's links at once, and deletes its audio.
func (a *API) handleStopLink(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	id, ok := pathID(w, r, "link_not_found", "no such link")
	if !ok {
		return
	}
	key, err := a.Links.Stop(r.Context(), user.ID, id)
	switch {
	case errors.Is(err, links.ErrNoLink):
		writeError(w, http.StatusNotFound, "link_not_found", "no such link")
		return
	case err != nil:
		a.Logger.Error("stopping a link", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not stop the link")
		return
	}
	a.deleteLinkAudio(r.Context(), key)
	w.WriteHeader(http.StatusNoContent)
}

// openLink finds the link of the token in the path, or answers the request
// itself. A link that never was, one that has expired and one its sender
// stopped are answered alike.
func (a *API) openLink(w http.ResponseWriter, r *http.Request) (links.Heard, bool) {
	// It can be stopped at any moment, and its address is its only key.
	w.Header().Set("Cache-Control", "private, no-store")
	w.Header().Set("Referrer-Policy", "no-referrer")
	w.Header().Set("X-Robots-Tag", "noindex")
	heard, err := a.Links.Open(r.Context(), r.PathValue("token"))
	switch {
	case errors.Is(err, links.ErrNoLink):
		writeError(w, http.StatusNotFound, "link_not_found", "this link has expired or was stopped")
		return links.Heard{}, false
	case err != nil:
		a.Logger.Error("opening a link", "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not open the link")
		return links.Heard{}, false
	}
	return heard, true
}

// handleListen says what a link holds, for the website's page, to anyone who
// has it.
func (a *API) handleListen(w http.ResponseWriter, r *http.Request) {
	heard, ok := a.openLink(w, r)
	if !ok {
		return
	}
	writeJSON(w, http.StatusOK, struct {
		Name      string    `json:"name"`
		Handle    string    `json:"handle"`
		Lang      string    `json:"lang"`
		Text      string    `json:"text"`
		ExpiresAt time.Time `json:"expires_at"`
	}{heard.SenderName, heard.SenderHandle, heard.Lang, heard.Text, heard.ExpiresAt})
}

// handleListenAudio sends a link's audio.
func (a *API) handleListenAudio(w http.ResponseWriter, r *http.Request) {
	heard, ok := a.openLink(w, r)
	if !ok {
		return
	}
	if err := serveAudio(w, r, a.LinkAudio, heard.AudioKey, "speech.wav"); err != nil {
		a.Logger.Error("opening a link's audio", "link_id", heard.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not read the audio")
	}
}

// handleReportLink reports what a link says, from its page, with an optional
// "reason". Whoever opened it has no account, so the report names no
// reporter. The report keeps its own copy, as for a message, so that stopping
// the link does not take it away. Pressing it again adds nothing.
func (a *API) handleReportLink(w http.ResponseWriter, r *http.Request) {
	heard, ok := a.openLink(w, r)
	if !ok {
		return
	}
	var body struct {
		Reason string `json:"reason"`
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	if body.Reason == "" {
		body.Reason = rooms.ReasonOther
	}
	if !rooms.ValidReason(body.Reason) {
		writeError(w, http.StatusBadRequest, "invalid_reason",
			"reason must be spam, harassment, hate, sexual, violence, self_harm or other")
		return
	}
	copied, err := copyAudio(r.Context(), a.LinkAudio, heard.AudioKey, a.Reports)
	if err != nil {
		a.Logger.Error("copying a reported link", "link_id", heard.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not send the report")
		return
	}
	id, created, err := a.Rooms.AddLinkReport(r.Context(), rooms.LinkReport{
		LinkID: heard.ID, SenderID: heard.SenderID, Lang: heard.Lang, Text: heard.Text, AudioKey: copied, Reason: body.Reason,
	})
	if err != nil || !created {
		a.deleteReportFile(r.Context(), copied) // nothing points at it
	}
	if err != nil {
		a.Logger.Error("adding a report", "link_id", heard.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not send the report")
		return
	}
	if created {
		a.Wake() // the notice to the owner
		a.Logger.Info("report received", "report_id", id, "reason", body.Reason, "about_link", heard.ID)
	}
	w.WriteHeader(http.StatusNoContent)
}

// stopLinks ends every link of the user's and deletes their audio. The
// database would drop the rows with the account, but not the files.
func (a *API) stopLinks(ctx context.Context, user accounts.User) error {
	keys, err := a.Links.StopAll(ctx, user.ID)
	if err != nil {
		a.Logger.Error("stopping a user's links", "user_id", user.ID, "error", err)
		return err
	}
	for _, key := range keys {
		a.deleteLinkAudio(ctx, key)
	}
	return nil
}

func (a *API) deleteLinkAudio(ctx context.Context, key string) {
	if err := a.LinkAudio.Delete(context.WithoutCancel(ctx), key); err != nil {
		a.Logger.Warn("deleting a link's audio", "error", err)
	}
}

// copyAudio copies a recording from one store to another, under a new key.
func copyAudio(ctx context.Context, from AudioStore, key string, to AudioStore) (copied string, err error) {
	file, err := from.Open(ctx, key)
	if err != nil {
		return "", err
	}
	defer file.Close()
	copied = rand.Text() + ".wav"
	if err := to.Put(ctx, copied, file); err != nil {
		return "", err
	}
	return copied, nil
}
