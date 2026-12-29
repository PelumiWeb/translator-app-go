package api

import (
	"errors"
	"net/http"
	"strings"
	"unicode/utf8"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
)

// maxSpeechChars caps the text of one request. A 30 second recording is a
// few hundred characters; this leaves room and stops abuse.
const maxSpeechChars = 2000

type createSpeechResponse struct {
	ID        string `json:"id"`
	Status    string `json:"status"`
	EventsURL string `json:"events_url"`
	AudioURL  string `json:"audio_url"`
}

// handleCreateSpeech asks for a text to be spoken in a given voice.
//
// It accepts multipart/form-data with the "text" to say, its language as
// "lang", and the voice to say it in: a "voice" file (a WAV sample of the
// voice to imitate), or, with no file, the signed-in user's kept voice. Like
// a transcription, it is queued and answered at once with 202 Accepted:
// follow events_url for progress, then fetch audio_url.
//
// The job works on its own copy of the voice and deletes it when it ends.
func (a *API) handleCreateSpeech(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	allowed, ok := a.mayUse(w, r, user)
	if !ok {
		return
	}
	if !a.CanSpeak {
		// 501 rather than 503: this is not a passing fault, so asking again
		// later gets the same answer, and the phones know not to retry it.
		writeError(w, http.StatusNotImplemented, "no_voice_engine", "this server has no voice engine")
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, a.MaxUploadBytes)

	idempotencyKey := r.Header.Get("Idempotency-Key")
	if idempotencyKey != "" && !idempotencyKeyPattern.MatchString(idempotencyKey) {
		writeError(w, http.StatusBadRequest, "invalid_idempotency_key", "Idempotency-Key must be 1 to 128 visible ASCII characters")
		return
	}

	if err := r.ParseMultipartForm(formMemory); err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			writeError(w, http.StatusRequestEntityTooLarge, "voice_too_large", "the upload exceeds the size limit")
			return
		}
		writeError(w, http.StatusBadRequest, "invalid_form", "expected multipart/form-data")
		return
	}
	defer r.MultipartForm.RemoveAll()

	lang := r.FormValue("lang")
	if !languageTag.MatchString(lang) {
		writeError(w, http.StatusBadRequest, "invalid_lang", `lang must be a language tag such as "es"`)
		return
	}

	text := strings.TrimSpace(r.FormValue("text"))
	if text == "" {
		writeError(w, http.StatusBadRequest, "missing_text", `the "text" to speak is required`)
		return
	}
	// Counted in characters, not bytes: one accented or non-Latin letter is
	// several bytes, and should not count for more than a plain one.
	if utf8.RuneCountInString(text) > maxSpeechChars {
		writeError(w, http.StatusBadRequest, "text_too_long", "the text is too long to speak in one request")
		return
	}

	key, voiceText, own, ok := a.speechVoice(w, r, user)
	if !ok {
		return
	}

	req := queue.Synthesis{TargetLang: lang, Text: text, VoiceKey: key, VoiceText: voiceText}
	if own {
		req.ShareableBy = user.ID
	}
	// The interpreter's speech in the user's voice counts against what they
	// may send, with their voice notes (ADR 0041). Only then is it recorded
	// whose it was: nothing else needs to know.
	if allowed != nil {
		req.UserID, req.Allowance = user.ID, allowed
	}
	id, created, err := a.Jobs.EnqueueSynthesis(r.Context(), req, idempotencyKey)
	if code, message := speechRefusal(err); code != "" {
		a.deleteAudio(r.Context(), key)
		// 429, as for a note past the limit. The phone speaks in its own voice instead.
		writeError(w, http.StatusTooManyRequests, code, message)
		return
	}
	if err != nil {
		a.Logger.Error("enqueueing synthesis", "error", err)
		a.deleteAudio(r.Context(), key)
		writeError(w, http.StatusInternalServerError, "internal", "could not create the job")
		return
	}

	status := queue.StatusQueued
	if created {
		a.Wake()
		// The text is not logged: it is what the user said.
		a.Logger.Info("synthesis enqueued", "job_id", id, "lang", lang, "chars", utf8.RuneCountInString(text))
	} else {
		a.deleteAudio(r.Context(), key)
		if current, err := a.Jobs.Status(r.Context(), id); err == nil {
			status = current
		}
		a.Logger.Info("repeated request matched an existing job", "job_id", id)
	}

	writeJSON(w, http.StatusAccepted, createSpeechResponse{
		ID:        id,
		Status:    status,
		EventsURL: "/v1/jobs/" + id + "/events",
		AudioURL:  "/v1/jobs/" + id + "/audio",
	})
}

// speechRefusal says which limit stopped a request to speak; "" when err is
// not about a limit.
func speechRefusal(err error) (code, message string) {
	switch {
	case errors.Is(err, allowance.ErrTrial):
		return "trial_limit_reached", "you have used the free trial's minutes in your voice"
	case errors.Is(err, allowance.ErrMonth):
		return "monthly_limit_reached", "you have used this month's minutes in your voice"
	case errors.Is(err, allowance.ErrDay):
		return "voice_limit_reached", "you have used the minutes in your voice that one day allows"
	}
	return "", ""
}

// handleJobAudio sends the audio a synthesis job produced.
func (a *API) handleJobAudio(w http.ResponseWriter, r *http.Request) {
	jobID := r.PathValue("id")
	if !uuidPattern.MatchString(jobID) {
		writeError(w, http.StatusNotFound, "job_not_found", "no such job")
		return
	}

	key, err := a.Jobs.ResultAudio(r.Context(), jobID)
	switch {
	case errors.Is(err, queue.ErrJobNotFound):
		writeError(w, http.StatusNotFound, "job_not_found", "no such speech job")
		return
	case errors.Is(err, queue.ErrNotReady):
		// 409 Conflict: the request is fine, the job is just not in a
		// state that has audio. The events stream says when it is.
		writeError(w, http.StatusConflict, "not_ready", "the audio is not available: the job is unfinished, failed, or its audio has expired")
		return
	case err != nil:
		a.Logger.Error("reading job result", "job_id", jobID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not read the job")
		return
	}

	if err := serveAudio(w, r, a.Audio, key, "speech.wav"); err != nil {
		a.Logger.Error("opening synthesized audio", "job_id", jobID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not read the audio")
	}
}
