package api

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"mime"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/allowance"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// RoomStore is what the handlers need from the rooms store.
type RoomStore interface {
	OpenPair(ctx context.Context, userID, otherID string) (roomID string, created bool, err error)
	Rooms(ctx context.Context, userID string) ([]rooms.Room, error)
	Room(ctx context.Context, userID, roomID string) (rooms.Room, error)
	Messages(ctx context.Context, userID, roomID, before string, limit int) ([]rooms.Message, error)
	Message(ctx context.Context, userID, messageID string) (rooms.Message, error)
	AddMessage(ctx context.Context, m rooms.NewMessage) (message rooms.Message, created bool, err error)
	Retry(ctx context.Context, userID, messageID string) (rooms.Message, error)
	RequestSpeech(ctx context.Context, userID, messageID, lang string) (rooms.Message, error)
	MarkRead(ctx context.Context, userID, roomID string) error
	ForgetSender(ctx context.Context, userID string) (audioKeys []string, err error)

	Block(ctx context.Context, blockerID, blockedID string) error
	Unblock(ctx context.Context, blockerID, blockedID string) error
	Blocked(ctx context.Context, blockerID string) ([]rooms.BlockedPerson, error)
	AddReport(ctx context.Context, r rooms.NewReport) (reportID string, err error)
	AddLinkReport(ctx context.Context, r rooms.LinkReport) (reportID string, created bool, err error)
	Usage(ctx context.Context, userID string, a *allowance.Allowance) (rooms.Usage, error)
}

// RoomChanges tells a user's open streams that something in their rooms changed.
type RoomChanges interface {
	Subscribe(userID string) (changes <-chan rooms.Change, unsubscribe func())
}

const (
	// A voice message is at most 30 seconds; the second spare covers
	// rounding on the phones.
	maxMessageMS = 31_000
	// Thirty seconds of speech is about 80 words. The limit keeps what the
	// translation and voice services are paid to process in check, and is the
	// same for a typed message.
	maxTranscriptChars = 1000

	defaultPage = 50
	maxPage     = 100
)

type roomResponse struct {
	ID          string           `json:"id"`
	People      []userResponse   `json:"people"` // everyone in it but the one asking
	LastMessage *messageResponse `json:"last_message"`
	Unread      int              `json:"unread"`
	// YouBlocked is true when the one asking has blocked the other person;
	// the person blocked sees false.
	YouBlocked bool      `json:"you_blocked"`
	CreatedAt  time.Time `json:"created_at"`
}

type messageResponse struct {
	ID         string              `json:"id"`
	RoomID     string              `json:"room_id"`
	SenderID   string              `json:"sender_id"`
	Mine       bool                `json:"mine"`
	Kind       string              `json:"kind"` // "voice" or "text"
	Lang       string              `json:"lang"`
	Transcript string              `json:"transcript"`
	DurationMS int                 `json:"duration_ms"`
	CreatedAt  time.Time           `json:"created_at"`
	Renditions []renditionResponse `json:"renditions"`
}

type renditionResponse struct {
	Lang     string `json:"lang"`
	Status   string `json:"status"`
	Text     string `json:"text,omitempty"`
	Voice    string `json:"voice,omitempty"`
	AudioURL string `json:"audio_url,omitempty"`
}

func roomJSON(r rooms.Room, viewer accounts.User) roomResponse {
	response := roomResponse{ID: r.ID, People: []userResponse{}, Unread: r.Unread, YouBlocked: r.YouBlocked, CreatedAt: r.CreatedAt}
	for _, p := range r.People {
		response.People = append(response.People, userResponse{ID: p.ID, DisplayName: p.DisplayName, Handle: p.Handle, Language: p.Language})
	}
	if r.Last != nil {
		last := messageJSON(*r.Last, viewer)
		response.LastMessage = &last
	}
	return response
}

// messageJSON shows a message as viewer sees it. The sender sees what it
// became in every language; a listener sees only their own.
func messageJSON(m rooms.Message, viewer accounts.User) messageResponse {
	response := messageResponse{
		ID: m.ID, RoomID: m.RoomID, SenderID: m.SenderID, Mine: m.SenderID == viewer.ID,
		Kind: m.Kind, Lang: m.Lang, Transcript: m.Transcript, DurationMS: m.DurationMS, CreatedAt: m.CreatedAt,
		Renditions: []renditionResponse{},
	}
	for _, r := range m.Renditions {
		if !response.Mine && r.Lang != viewer.Language {
			continue
		}
		rendition := renditionResponse{Lang: r.Lang, Status: r.Status, Text: r.Text, Voice: r.Voice}
		if r.Status == rooms.StatusReady && (r.Voice == rooms.VoiceOwn || r.Voice == rooms.VoiceOriginal) {
			rendition.AudioURL = "/v1/messages/" + m.ID + "/audio?lang=" + r.Lang
		}
		response.Renditions = append(response.Renditions, rendition)
	}
	return response
}

// handleOpenRoom opens a room with the person whose ID is given as "handle",
// or returns the one the two already have. It opens at once: there is no
// request for the other person to accept (the owner's choice, 2026-10-31).
func (a *API) handleOpenRoom(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	var body struct {
		Handle string `json:"handle"`
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	if user.Language == "" {
		writeError(w, http.StatusConflict, "profile_incomplete", "choose the language you speak first")
		return
	}
	person, ok := a.findUser(w, r, body.Handle)
	if !ok {
		return
	}
	if person.ID == user.ID {
		writeError(w, http.StatusBadRequest, "cannot_add_self", "that is your own ID")
		return
	}

	roomID, created, err := a.Rooms.OpenPair(r.Context(), user.ID, person.ID)
	if err != nil {
		a.Logger.Error("opening a room", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not open the room")
		return
	}
	room, err := a.Rooms.Room(r.Context(), user.ID, roomID)
	if err != nil {
		a.Logger.Error("reading a room", "room_id", roomID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not open the room")
		return
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	writeJSON(w, status, roomJSON(room, user))
}

func (a *API) handleListRooms(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	found, err := a.Rooms.Rooms(r.Context(), user.ID)
	if err != nil {
		a.Logger.Error("listing rooms", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not list the rooms")
		return
	}
	response := struct {
		Rooms []roomResponse `json:"rooms"`
	}{Rooms: []roomResponse{}}
	for _, room := range found {
		response.Rooms = append(response.Rooms, roomJSON(room, user))
	}
	writeJSON(w, http.StatusOK, response)
}

func (a *API) handleGetRoom(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	roomID, ok := pathID(w, r, "room_not_found", "no such room")
	if !ok {
		return
	}
	room, err := a.Rooms.Room(r.Context(), user.ID, roomID)
	if !a.roomFound(w, err, user) {
		return
	}
	writeJSON(w, http.StatusOK, roomJSON(room, user))
}

// handleListMessages returns a room's messages, oldest first: the newest
// page, or with ?before=<message id>, the page before it.
func (a *API) handleListMessages(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	roomID, ok := pathID(w, r, "room_not_found", "no such room")
	if !ok {
		return
	}
	before := r.URL.Query().Get("before")
	if before != "" && !uuidPattern.MatchString(before) {
		writeError(w, http.StatusBadRequest, "invalid_before", "before must be a message id")
		return
	}
	limit := defaultPage
	if v := r.URL.Query().Get("limit"); v != "" {
		n, err := strconv.Atoi(v)
		if err != nil || n < 1 || n > maxPage {
			writeError(w, http.StatusBadRequest, "invalid_limit", fmt.Sprintf("limit must be 1 to %d", maxPage))
			return
		}
		limit = n
	}

	found, err := a.Rooms.Messages(r.Context(), user.ID, roomID, before, limit)
	if !a.roomFound(w, err, user) {
		return
	}
	response := struct {
		Messages []messageResponse `json:"messages"`
	}{Messages: []messageResponse{}}
	for _, m := range found {
		response.Messages = append(response.Messages, messageJSON(m, user))
	}
	writeJSON(w, http.StatusOK, response)
}

// handleSendMessage adds a message to a room and starts delivering it.
//
// A voice note is multipart/form-data with the "audio" (a WAV recording of up
// to 30 seconds), its "transcript", made on the phone, and "duration_ms". A
// text message is JSON with the "text". Either may give the "lang" it is in,
// which defaults to the sender's. An Idempotency-Key header, as for jobs,
// makes a resend safe.
func (a *API) handleSendMessage(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	roomID, ok := pathID(w, r, "room_not_found", "no such room")
	if !ok {
		return
	}
	idempotencyKey := r.Header.Get("Idempotency-Key")
	if idempotencyKey != "" && !idempotencyKeyPattern.MatchString(idempotencyKey) {
		writeError(w, http.StatusBadRequest, "invalid_idempotency_key", "Idempotency-Key must be 1 to 128 printable ASCII characters")
		return
	}
	// Before the upload is read, so a refused note's recording is never stored.
	allowed, ok := a.mayUse(w, r, user)
	if !ok {
		return
	}

	// One endpoint for both kinds, told apart by the body's type: a message
	// is a message, whatever it carries, and the phones page through one list.
	var m rooms.NewMessage
	if mediaType, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type")); mediaType == "application/json" {
		m, ok = a.readTextMessage(w, r, user)
	} else {
		m, ok = a.readVoiceMessage(w, r, user)
	}
	if !ok {
		return
	}
	m.RoomID, m.SenderID, m.IdempotencyKey, m.Allowance = roomID, user.ID, idempotencyKey, allowed

	message, created, err := a.Rooms.AddMessage(r.Context(), m)
	if (err != nil || !created) && m.AudioKey != "" {
		// Not kept, or the same message was kept before, with its own copy.
		a.deleteMessageFile(r.Context(), m.AudioKey)
	}
	switch {
	case errors.Is(err, rooms.ErrNoRoom):
		writeError(w, http.StatusNotFound, "room_not_found", "no such room")
		return
	case errors.Is(err, rooms.ErrRoomClosed):
		writeError(w, http.StatusConflict, "room_closed", "no one else is in this room any more")
		return
	// 429, which the phones do not retry: sending again soon would be refused too.
	case errors.Is(err, rooms.ErrVoiceLimit):
		writeError(w, http.StatusTooManyRequests, "voice_limit_reached", "you have sent as many voice notes as one day allows")
		return
	case errors.Is(err, rooms.ErrTextLimit):
		writeError(w, http.StatusTooManyRequests, "text_limit_reached", "you have sent as many messages as one day allows")
		return
	case errors.Is(err, rooms.ErrTrialLimit):
		writeError(w, http.StatusTooManyRequests, "trial_limit_reached", "you have sent as much as the free trial allows")
		return
	case errors.Is(err, rooms.ErrMonthLimit):
		writeError(w, http.StatusTooManyRequests, "monthly_limit_reached", "you have sent as much as this month includes")
		return
	case sendRefused(w, err):
		return
	case err != nil:
		a.Logger.Error("adding a message", "user_id", user.ID, "room_id", roomID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not send the message")
		return
	}
	status := http.StatusOK
	if created {
		a.Wake()
		status = http.StatusCreated
	}
	writeJSON(w, status, messageJSON(message, user))
}

// readVoiceMessage reads a voice note's form and stores its recording, or
// answers the request itself and returns false.
func (a *API) readVoiceMessage(w http.ResponseWriter, r *http.Request, user accounts.User) (rooms.NewMessage, bool) {
	r.Body = http.MaxBytesReader(w, r.Body, a.MaxUploadBytes)
	if err := r.ParseMultipartForm(formMemory); err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			writeError(w, http.StatusRequestEntityTooLarge, "audio_too_large", "the upload exceeds the size limit")
			return rooms.NewMessage{}, false
		}
		writeError(w, http.StatusBadRequest, "invalid_form", "expected multipart/form-data, or JSON for a text message")
		return rooms.NewMessage{}, false
	}
	defer r.MultipartForm.RemoveAll()

	transcript := strings.TrimSpace(r.FormValue("transcript"))
	if transcript == "" || utf8.RuneCountInString(transcript) > maxTranscriptChars {
		writeError(w, http.StatusBadRequest, "invalid_transcript", fmt.Sprintf("the transcript is 1 to %d characters", maxTranscriptChars))
		return rooms.NewMessage{}, false
	}
	durationMS, err := strconv.Atoi(r.FormValue("duration_ms"))
	if err != nil || durationMS < 1 || durationMS > maxMessageMS {
		writeError(w, http.StatusBadRequest, "invalid_duration", "a voice message is at most 30 seconds")
		return rooms.NewMessage{}, false
	}
	lang, ok := messageLang(w, r.FormValue("lang"), user)
	if !ok {
		return rooms.NewMessage{}, false
	}
	file, _, err := r.FormFile("audio")
	if err != nil {
		writeError(w, http.StatusBadRequest, "missing_audio", `the "audio" file is required`)
		return rooms.NewMessage{}, false
	}
	defer file.Close()
	if !isWAV(file) {
		writeError(w, http.StatusBadRequest, "unsupported_audio", "the audio must be a WAV file")
		return rooms.NewMessage{}, false
	}

	key := rand.Text() + ".wav"
	if err := a.Messages.Put(r.Context(), key, file); err != nil {
		a.Logger.Error("storing a message", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not store the message")
		return rooms.NewMessage{}, false
	}
	return rooms.NewMessage{Kind: rooms.KindVoice, Lang: lang, Transcript: transcript, AudioKey: key, DurationMS: durationMS}, true
}

// readTextMessage reads a text message, or answers the request itself and
// returns false.
func (a *API) readTextMessage(w http.ResponseWriter, r *http.Request, user accounts.User) (rooms.NewMessage, bool) {
	var body struct {
		Text string `json:"text"`
		Lang string `json:"lang"`
	}
	if !decodeJSON(w, r, &body) {
		return rooms.NewMessage{}, false
	}
	text := strings.TrimSpace(body.Text)
	if text == "" || utf8.RuneCountInString(text) > maxTranscriptChars {
		writeError(w, http.StatusBadRequest, "invalid_text", fmt.Sprintf("a message is 1 to %d characters", maxTranscriptChars))
		return rooms.NewMessage{}, false
	}
	lang, ok := messageLang(w, body.Lang, user)
	if !ok {
		return rooms.NewMessage{}, false
	}
	return rooms.NewMessage{Kind: rooms.KindText, Lang: lang, Transcript: text}, true
}

// messageLang is the language a message is in: lang, or when it is not
// given, the sender's.
func messageLang(w http.ResponseWriter, lang string, user accounts.User) (string, bool) {
	if lang == "" {
		lang = user.Language
	}
	if !languageTag.MatchString(lang) {
		writeError(w, http.StatusBadRequest, "invalid_lang", `lang must be a language tag such as "es"`)
		return "", false
	}
	return lang, true
}

func (a *API) handleMarkRead(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	roomID, ok := pathID(w, r, "room_not_found", "no such room")
	if !ok {
		return
	}
	if !a.roomFound(w, a.Rooms.MarkRead(r.Context(), user.ID, roomID), user) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *API) handleGetMessage(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	messageID, ok := pathID(w, r, "message_not_found", "no such message")
	if !ok {
		return
	}
	message, err := a.Rooms.Message(r.Context(), user.ID, messageID)
	if !a.messageFound(w, err, user) {
		return
	}
	writeJSON(w, http.StatusOK, messageJSON(message, user))
}

// handleRetryMessage tries again to deliver a message whose translation
// failed. Only its sender may ask.
func (a *API) handleRetryMessage(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	messageID, ok := pathID(w, r, "message_not_found", "no such message")
	if !ok {
		return
	}
	message, err := a.Rooms.Retry(r.Context(), user.ID, messageID)
	if sendRefused(w, err) || !a.messageFound(w, err, user) {
		return
	}
	a.Wake()
	writeJSON(w, http.StatusOK, messageJSON(message, user))
}

// handleRequestSpeech asks for a text message to be spoken in its sender's
// voice, in one language (?lang=), and answers with the message: its
// rendition "speaking" until the voice is made, which the room's stream
// announces. A listener may ask for their own language; the sender, for any
// of the room's. The voice is made once, then kept.
func (a *API) handleRequestSpeech(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	messageID, ok := pathID(w, r, "message_not_found", "no such message")
	if !ok {
		return
	}
	message, err := a.Rooms.Message(r.Context(), user.ID, messageID)
	if !a.messageFound(w, err, user) {
		return
	}
	lang := r.URL.Query().Get("lang")
	// messageJSON shows exactly the renditions this user may see.
	visible := slices.ContainsFunc(messageJSON(message, user).Renditions, func(r renditionResponse) bool { return r.Lang == lang })
	if !visible {
		writeError(w, http.StatusNotFound, "no_rendition", "this message has no version in that language for you")
		return
	}

	message, err = a.Rooms.RequestSpeech(r.Context(), user.ID, messageID, lang)
	switch {
	case err == nil:
	case errors.Is(err, rooms.ErrNotText):
		writeError(w, http.StatusConflict, "not_text", "a voice note is spoken already")
		return
	case errors.Is(err, rooms.ErrNotReady):
		writeError(w, http.StatusConflict, "not_ready", "the words are not ready in that language yet")
		return
	default:
		a.messageFound(w, err, user) // deleted meanwhile, or the database failed
		return
	}
	a.Wake()
	writeJSON(w, http.StatusOK, messageJSON(message, user))
}

// handleMessageAudio sends a message's audio in one language (?lang=): the
// sender's recording for the language it was said in, or for another, the
// translation spoken in the sender's voice, once it is ready.
func (a *API) handleMessageAudio(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	messageID, ok := pathID(w, r, "message_not_found", "no such message")
	if !ok {
		return
	}
	message, err := a.Rooms.Message(r.Context(), user.ID, messageID)
	if !a.messageFound(w, err, user) {
		return
	}
	lang := r.URL.Query().Get("lang")
	key := ""
	if lang == "" || lang == message.Lang {
		key = message.AudioKey
	}
	for _, rendition := range message.Renditions {
		if rendition.Lang != lang || rendition.Status != rooms.StatusReady {
			continue
		}
		switch rendition.Voice {
		case rooms.VoiceOwn:
			key = rendition.AudioKey
		case rooms.VoiceOriginal:
			key = message.AudioKey
		}
	}
	if key == "" {
		writeError(w, http.StatusNotFound, "no_audio", "there is no audio of this message in that language, or not yet")
		return
	}
	if err := serveAudio(w, r, a.Messages, key, "message.wav"); err != nil {
		a.Logger.Error("opening message audio", "message_id", messageID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not read the audio")
	}
}

// handleRoomChanges streams a "room" event, as Server-Sent Events, whenever
// something in one of the user's rooms changes. The events carry only which
// room and message; the phone fetches what it shows. They are not kept, so a
// phone that reconnects fetches everything again instead of replaying.
func (a *API) handleRoomChanges(w http.ResponseWriter, r *http.Request, user accounts.User, _ string) {
	changes, unsubscribe := a.Changes.Subscribe(user.ID)
	defer unsubscribe()

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.WriteHeader(http.StatusOK)
	flusher := http.NewResponseController(w)

	// "ready" says the subscription is in place: anything the phone fetches
	// after it is at least as new as what the stream will report.
	if _, err := fmt.Fprint(w, "event: ready\ndata: {}\n\n"); err != nil {
		return
	}
	if err := flusher.Flush(); err != nil {
		return
	}

	heartbeat := time.NewTicker(a.Heartbeat)
	defer heartbeat.Stop()
	for {
		select {
		case <-r.Context().Done():
			return
		case <-a.Stopping:
			return
		case change, ok := <-changes:
			if !ok {
				return // cut off for falling behind; the phone reconnects
			}
			data, err := json.Marshal(change)
			if err != nil {
				return
			}
			if _, err := fmt.Fprintf(w, "event: room\ndata: %s\n\n", data); err != nil {
				return
			}
			if err := flusher.Flush(); err != nil {
				return
			}
		case <-heartbeat.C:
			if _, err := fmt.Fprint(w, ": keep-alive\n\n"); err != nil {
				return
			}
			if err := flusher.Flush(); err != nil {
				return
			}
		}
	}
}

// forgetMessages deletes what the user said in their rooms, and its audio,
// before their account goes. It logs its own errors.
func (a *API) forgetMessages(ctx context.Context, user accounts.User) error {
	keys, err := a.Rooms.ForgetSender(ctx, user.ID)
	if err != nil {
		a.Logger.Error("deleting a user's messages", "user_id", user.ID, "error", err)
		return err
	}
	for _, key := range keys {
		a.deleteMessageFile(ctx, key)
	}
	return nil
}

func (a *API) deleteMessageFile(ctx context.Context, key string) {
	if err := a.Messages.Delete(context.WithoutCancel(ctx), key); err != nil {
		a.Logger.Warn("deleting a message file", "error", err)
	}
}

// pathID returns the {id} in the path, or answers 404 itself when it is not
// a uuid, which Postgres would reject with an error.
func pathID(w http.ResponseWriter, r *http.Request, code, message string) (string, bool) {
	id := r.PathValue("id")
	if !uuidPattern.MatchString(id) {
		writeError(w, http.StatusNotFound, code, message)
		return "", false
	}
	return id, true
}

// roomFound answers the request itself when err is not nil, and reports
// whether the caller should go on.
func (a *API) roomFound(w http.ResponseWriter, err error, user accounts.User) bool {
	switch {
	case err == nil:
		return true
	case errors.Is(err, rooms.ErrNoRoom):
		writeError(w, http.StatusNotFound, "room_not_found", "no such room")
	default:
		a.Logger.Error("reading a room", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not read the room")
	}
	return false
}

// messageFound is roomFound for a message.
func (a *API) messageFound(w http.ResponseWriter, err error, user accounts.User) bool {
	switch {
	case err == nil:
		return true
	case errors.Is(err, rooms.ErrNoMessage):
		writeError(w, http.StatusNotFound, "message_not_found", "no such message")
	default:
		a.Logger.Error("reading a message", "user_id", user.ID, "error", err)
		writeError(w, http.StatusInternalServerError, "internal", "could not read the message")
	}
	return false
}
