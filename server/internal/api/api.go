// Package api holds the HTTP handlers.
package api

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/models"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// The interfaces below list exactly what the handlers use from the rest of
// the server. Go interfaces are satisfied implicitly, so the package that
// uses a dependency declares the interface, as small as it can. The real
// types (*pgxpool.Pool, *queue.Store, *queue.Bus, *storage.Local) fit
// without knowing these exist, and tests pass small fakes instead.

type Pinger interface {
	Ping(ctx context.Context) error
}

type JobStore interface {
	EnqueueOnce(ctx context.Context, sourceLang, audioKey, idempotencyKey string) (id string, created bool, err error)
	EnqueueSynthesis(ctx context.Context, req queue.Synthesis, idempotencyKey string) (id string, created bool, err error)
	ResultAudio(ctx context.Context, jobID string) (key string, err error)
	ShareableSpeech(ctx context.Context, jobID, userID string) (queue.Speech, error)
	Status(ctx context.Context, jobID string) (string, error)
	Events(ctx context.Context, jobID string, afterSeq int) ([]queue.Event, error)
}

type EventSubscriber interface {
	Subscribe(jobID string) (events <-chan queue.Event, unsubscribe func())
}

type AudioStore interface {
	Put(ctx context.Context, key string, r io.Reader) error
	Open(ctx context.Context, key string) (io.ReadSeekCloser, error)
	Delete(ctx context.Context, key string) error
}

type ModelCatalog interface {
	List() []models.Model
	Get(id string) (models.Model, error)
	Open(id string) (file io.ReadSeekCloser, modified time.Time, err error)
}

// API carries the handlers' dependencies. The handlers are methods on it,
// which is how they reach those dependencies without any global state.
type API struct {
	Logger *slog.Logger
	DB     Pinger
	Jobs   JobStore
	Events EventSubscriber
	Audio  AudioStore
	Models ModelCatalog

	Accounts AccountStore
	Apple    TokenVerifier
	// Google is nil when the server has no Google client ID; signing in
	// with Google is then refused.
	Google TokenVerifier
	// TestAccounts is nil when the server has none; signing in with an
	// email address is then refused.
	TestAccounts CodeChecker
	// Voices holds users' kept voice samples, apart from job audio (ADR 0016).
	Voices AudioStore

	Rooms   RoomStore
	Changes RoomChanges
	// Messages holds the audio of room messages: the senders' recordings and
	// the translations spoken in their voices.
	Messages AudioStore
	// Reports holds copies of reported recordings, each kept until its report
	// is closed (ADR 0035).
	Reports AudioStore

	// Links keeps listening links, and LinkAudio each one's copy of the
	// speech, until it expires or is stopped (ADR 0042).
	Links     LinkStore
	LinkAudio AudioStore

	// Wake nudges an idle worker after a job is enqueued.
	Wake func()
	// Stopping is closed when the server begins to shut down. Event streams
	// end then; otherwise they would keep the server from ever stopping.
	Stopping <-chan struct{}

	MaxUploadBytes int64
	Heartbeat      time.Duration // gap between keep-alive comments on a stream

	// CanSpeak is false when the server has no voice engine. Requests to
	// speak are then refused at once, instead of queuing work nobody can do.
	CanSpeak bool

	// Waitlist keeps the website's sign-ups for invitations (ADR 0030).
	Waitlist WaitlistStore

	// AppleTokens revokes a deleted account's Sign in with Apple, and keeps
	// what is needed to; nil when the server has no Sign in with Apple key.
	AppleTokens AppleTokenService

	// Billing keeps who has paid (ADR 0034); nil on a server that takes no
	// purchases. RequireSubscription decides whether sending needs one: off
	// until the iPhone build with the paywall is out (BILLING=on).
	Billing             Billing
	RequireSubscription bool
	// TrialLimits is the free trial's cap, counted over the whole trial.
	TrialLimits rooms.Limits
	// MonthLimits is what a month's subscription includes, and
	// SubscriberDayLimits how much of it can go in any 24 hours (ADR 0041).
	MonthLimits         rooms.Limits
	SubscriberDayLimits rooms.Limits
	// DuoMonthLimits is what a Duo plan's month includes, for its two people
	// together (ADR 0043). The day's limit is each person's own.
	DuoMonthLimits rooms.Limits
}

// Handler builds the routes. Since Go 1.22 the standard ServeMux matches on
// method and path, so no router library is needed.
func (a *API) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", a.handleHealth)
	// Transcribing and speaking cost money (the server's time, Fish Audio),
	// so a public server does them only for people signed in.
	mux.HandleFunc("POST /v1/jobs", a.signedIn(a.handleCreateJob))
	mux.HandleFunc("GET /v1/jobs/{id}/events", a.handleJobEvents)
	mux.HandleFunc("POST /v1/speech", a.signedIn(a.handleCreateSpeech))
	mux.HandleFunc("GET /v1/jobs/{id}/audio", a.handleJobAudio)
	mux.HandleFunc("POST /v1/sessions/apple", a.handleSignIn(accounts.ProviderApple, a.Apple))
	mux.HandleFunc("POST /v1/sessions/google", a.handleSignIn(accounts.ProviderGoogle, a.Google))
	mux.HandleFunc("POST /v1/sessions/email", a.handleEmailSignIn)
	mux.HandleFunc("DELETE /v1/sessions/current", a.signedIn(a.handleSignOut))
	mux.HandleFunc("PUT /v1/sessions/current/push", a.signedIn(a.handlePutPush))
	mux.HandleFunc("GET /v1/me", a.signedIn(a.handleGetMe))
	mux.HandleFunc("PATCH /v1/me", a.signedIn(a.handleUpdateMe))
	mux.HandleFunc("DELETE /v1/me", a.signedIn(a.handleDeleteMe))
	mux.HandleFunc("PUT /v1/me/voice", a.signedIn(a.handlePutVoice))
	mux.HandleFunc("GET /v1/me/voice", a.signedIn(a.handleGetVoice))
	mux.HandleFunc("GET /v1/me/voice/audio", a.signedIn(a.handleVoiceAudio))
	mux.HandleFunc("DELETE /v1/me/voice", a.signedIn(a.handleDeleteVoice))
	mux.HandleFunc("GET /v1/handles/{handle}", a.signedIn(a.handleCheckHandle))
	mux.HandleFunc("GET /v1/users/{handle}", a.signedIn(a.handleFindUser))
	mux.HandleFunc("GET /v1/me/events", a.signedIn(a.handleRoomChanges))
	mux.HandleFunc("POST /v1/rooms", a.signedIn(a.handleOpenRoom))
	mux.HandleFunc("GET /v1/rooms", a.signedIn(a.handleListRooms))
	mux.HandleFunc("GET /v1/rooms/{id}", a.signedIn(a.handleGetRoom))
	mux.HandleFunc("GET /v1/rooms/{id}/messages", a.signedIn(a.handleListMessages))
	mux.HandleFunc("POST /v1/rooms/{id}/messages", a.signedIn(a.handleSendMessage))
	mux.HandleFunc("POST /v1/rooms/{id}/read", a.signedIn(a.handleMarkRead))
	mux.HandleFunc("GET /v1/messages/{id}", a.signedIn(a.handleGetMessage))
	mux.HandleFunc("POST /v1/messages/{id}/retry", a.signedIn(a.handleRetryMessage))
	mux.HandleFunc("POST /v1/messages/{id}/speech", a.signedIn(a.handleRequestSpeech))
	mux.HandleFunc("GET /v1/messages/{id}/audio", a.signedIn(a.handleMessageAudio))
	mux.HandleFunc("POST /v1/blocks", a.signedIn(a.handleBlock))
	mux.HandleFunc("DELETE /v1/blocks/{id}", a.signedIn(a.handleUnblock))
	mux.HandleFunc("GET /v1/me/blocks", a.signedIn(a.handleListBlocked))
	mux.HandleFunc("POST /v1/reports", a.signedIn(a.handleReport))
	mux.HandleFunc("POST /v1/listening-links", a.signedIn(a.handleCreateLink))
	mux.HandleFunc("GET /v1/me/listening-links", a.signedIn(a.handleListLinks))
	mux.HandleFunc("DELETE /v1/listening-links/{id}", a.signedIn(a.handleStopLink))
	// From the website, by whoever has the link: its token is the proof.
	mux.HandleFunc("GET /v1/listen/{token}", a.handleListen)
	mux.HandleFunc("GET /v1/listen/{token}/audio", a.handleListenAudio)
	mux.HandleFunc("POST /v1/listen/{token}/report", a.handleReportLink)
	mux.HandleFunc("GET /v1/me/subscription", a.signedIn(a.handleGetSubscription))
	mux.HandleFunc("GET /v1/me/duo", a.signedIn(a.duo(a.handleGetDuo)))
	mux.HandleFunc("POST /v1/me/duo/seat", a.signedIn(a.duo(a.handleInviteToDuo)))
	mux.HandleFunc("DELETE /v1/me/duo/seat", a.signedIn(a.duo(a.handleLeaveDuo)))
	mux.HandleFunc("POST /v1/me/duo/invitations/{id}/accept", a.signedIn(a.duo(a.handleAcceptDuo)))
	mux.HandleFunc("DELETE /v1/me/duo/invitations/{id}", a.signedIn(a.duo(a.handleDeclineDuo)))
	mux.HandleFunc("POST /v1/me/subscription/apple", a.signedIn(a.handleApplePurchase))
	// From Apple, with no sign-in: the payload's signature is the proof.
	mux.HandleFunc("POST /v1/billing/apple/notifications", a.handleAppleNotification)
	mux.HandleFunc("GET /v1/models/manifest", a.handleModelManifest)
	mux.HandleFunc("GET /v1/models/{id}", a.handleModelDownload)
	// From the website, by people who have no account yet.
	mux.HandleFunc("POST /v1/waitlist", a.handleJoinWaitlist)
	return mux
}

func (a *API) handleHealth(w http.ResponseWriter, r *http.Request) {
	if err := a.DB.Ping(r.Context()); err != nil {
		a.Logger.Error("health check: database unreachable", "error", err)
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"status": "unavailable"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	// Headers must be set before WriteHeader; after it they are ignored.
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	// An encode error here means the client went away; nothing useful to do.
	_ = json.NewEncoder(w).Encode(body)
}

// errorBody is the one error shape every endpoint returns.
type errorBody struct {
	Error struct {
		Code    string `json:"code"`
		Message string `json:"message"`
	} `json:"error"`
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	var body errorBody
	body.Error.Code = code
	body.Error.Message = message
	writeJSON(w, status, body)
}
