package api

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/accounts"
	"github.com/PelumiWeb/translator-app-go/server/internal/billing"
	"github.com/PelumiWeb/translator-app-go/server/internal/links"
	"github.com/PelumiWeb/translator-app-go/server/internal/queue"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// linksWorld is a rooms world with the real job store, where the interpreter
// has spoken for ada.
type linksWorld struct {
	roomsWorld
	jobs *queue.Store
}

func newLinksWorld(t *testing.T) linksWorld {
	t.Helper()
	w := linksWorld{roomsWorld: newRoomsWorld(t, map[string]string{"ada": "en", "rosa": "es"})}
	w.jobs = queue.NewStore(w.db)
	w.api.Jobs = w.jobs
	return w
}

func (w linksWorld) id(t *testing.T, who string) string {
	t.Helper()
	user, err := w.api.Accounts.UserForToken(context.Background(), w.tokens[who])
	if err != nil {
		t.Fatal(err)
	}
	return user.ID
}

// spoke makes a finished speech job that shareableBy may share, and returns
// its ID.
func (w linksWorld) spoke(t *testing.T, shareableBy, text string) string {
	t.Helper()
	ctx := context.Background()
	id, _, err := w.jobs.EnqueueSynthesis(ctx, queue.Synthesis{TargetLang: "es", Text: text, VoiceKey: "voice.wav", ShareableBy: shareableBy}, "")
	if err != nil {
		t.Fatal(err)
	}
	job, err := w.jobs.Claim(ctx, time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	if err := w.api.Audio.Put(ctx, id+".wav", strings.NewReader("speech of "+text)); err != nil {
		t.Fatal(err)
	}
	if err := w.jobs.CompleteSynthesis(ctx, job, id+".wav", 1000); err != nil {
		t.Fatal(err)
	}
	return id
}

func (w linksWorld) link(t *testing.T, who, text string) linkResponse {
	t.Helper()
	rec := w.do(http.MethodPost, "/v1/listening-links", who, `{"job_id":"`+w.spoke(t, w.id(t, who), text)+`"}`)
	var link linkResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &link); err != nil || rec.Code != http.StatusCreated || link.Token == "" {
		t.Fatalf("making a link: status %d, body %s", rec.Code, rec.Body)
	}
	return link
}

func (w linksWorld) audioKeys() []string { return w.api.LinkAudio.(*fakeAudio).keys() }

func TestALinkPlaysForAnyoneWhoHasIt(t *testing.T) {
	w := newLinksWorld(t)
	link := w.link(t, "ada", "hola a todos")
	if got := time.Until(link.ExpiresAt); got < links.Lifetime-time.Minute || got > links.Lifetime {
		t.Errorf("it works for %v, want %v", got, links.Lifetime)
	}

	rec := send(w.api, http.MethodGet, "/v1/listen/"+link.Token, "", "")
	var page struct{ Name, Handle, Lang, Text string }
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
		t.Fatal(err)
	}
	if page.Handle != "ada.id" || page.Lang != "es" || page.Text != "hola a todos" {
		t.Errorf("page = %+v", page)
	}
	if rec.Header().Get("Referrer-Policy") != "no-referrer" || rec.Header().Get("Cache-Control") != "private, no-store" {
		t.Errorf("headers = %v", rec.Header())
	}
	if rec := send(w.api, http.MethodGet, "/v1/listen/"+link.Token+"/audio", "", ""); rec.Body.String() != "speech of hola a todos" {
		t.Errorf("audio: status %d, body %q", rec.Code, rec.Body)
	}
	// The list does not give the token again.
	if rec := w.do(http.MethodGet, "/v1/me/listening-links", "ada", ""); !strings.Contains(rec.Body.String(), link.ID) || strings.Contains(rec.Body.String(), link.Token) {
		t.Errorf("list = %s", rec.Body)
	}
}

func TestOnlyOnesOwnVoiceMakesALink(t *testing.T) {
	w := newLinksWorld(t)
	for name, job := range map[string]string{
		"someone else's speech":       w.spoke(t, w.id(t, "rosa"), "de Rosa"),
		"speech in an uploaded voice": w.spoke(t, "", "de nadie"),
		"no such job":                 testJobID,
		"not an ID":                   "x",
	} {
		rec := w.do(http.MethodPost, "/v1/listening-links", "ada", `{"job_id":"`+job+`"}`)
		if rec.Code != http.StatusNotFound || errorCode(rec.Body.Bytes()) != "speech_not_found" {
			t.Errorf("%s: status %d, body %s; want 404", name, rec.Code, rec.Body)
		}
	}
	if keys := w.audioKeys(); len(keys) != 0 {
		t.Errorf("refused links left audio: %v", keys)
	}
	// Once its audio has expired, a job no longer says who asked for it.
	job := w.spoke(t, w.id(t, "ada"), "hola")
	if _, err := w.jobs.TakeExpiredResults(context.Background(), -time.Minute); err != nil {
		t.Fatal(err)
	}
	if rec := w.do(http.MethodPost, "/v1/listening-links", "ada", `{"job_id":"`+job+`"}`); rec.Code != http.StatusNotFound {
		t.Errorf("expired speech: status %d, want 404", rec.Code)
	}
	var linked int
	if err := w.db.QueryRow(context.Background(), `SELECT count(*) FROM jobs WHERE shareable_by IS NOT NULL`).Scan(&linked); err != nil || linked != 0 {
		t.Errorf("%d expired jobs still say who asked (%v)", linked, err)
	}
}

// The speech endpoint marks as shareable only what the kept voice speaks.
func TestSpeechInTheKeptVoiceCanBeShared(t *testing.T) {
	w := newLinksWorld(t)
	speak := func(voice []byte) {
		t.Helper()
		req := speechRequest(t, "es", "hola", voice)
		req.Header.Set("Authorization", "Bearer "+w.tokens["ada"])
		if rec := serve(w.api, req); rec.Code != http.StatusAccepted {
			t.Fatalf("status %d, body %s", rec.Code, rec.Body)
		}
	}
	shareable := func() (n int) {
		t.Helper()
		if err := w.db.QueryRow(context.Background(), `SELECT count(*) FROM jobs WHERE shareable_by = $1`, w.id(t, "ada")).Scan(&n); err != nil {
			t.Fatal(err)
		}
		return n
	}
	speak(wavBytes(10))
	if n := shareable(); n != 0 {
		t.Errorf("speech in an uploaded voice can be shared")
	}
	ctx := context.Background()
	if err := w.api.Voices.Put(ctx, "ada.wav", strings.NewReader(string(wavBytes(10)))); err != nil {
		t.Fatal(err)
	}
	if _, err := w.db.Exec(ctx, `INSERT INTO voices (user_id, blob_key, consent_version) VALUES ($1, 'ada.wav', 'test')`, w.id(t, "ada")); err != nil {
		t.Fatal(err)
	}
	speak(nil)
	if n := shareable(); n != 1 {
		t.Errorf("%d jobs in the kept voice can be shared, want 1", n)
	}
}

func TestALinkThatNoLongerWorksSaysNothingOfWhy(t *testing.T) {
	ctx := context.Background()
	for _, tt := range []struct {
		name      string
		stop      func(t *testing.T, w linksWorld, l linkResponse)
		keepAudio bool // until the sweep, or for good
	}{
		{"stopped", func(t *testing.T, w linksWorld, l linkResponse) {
			if rec := w.do(http.MethodDelete, "/v1/listening-links/"+l.ID, "rosa", ""); rec.Code != http.StatusNotFound {
				t.Errorf("someone else stopping it: status %d, want 404", rec.Code)
			}
			if rec := w.do(http.MethodDelete, "/v1/listening-links/"+l.ID, "ada", ""); rec.Code != http.StatusNoContent {
				t.Errorf("stopping it: status %d", rec.Code)
			}
		}, false},
		{"expired", func(t *testing.T, w linksWorld, _ linkResponse) {
			if _, err := w.db.Exec(ctx, `UPDATE listening_links SET expires_at = now()`); err != nil {
				t.Fatal(err)
			}
		}, true},
		{"its sender suspended", func(t *testing.T, w linksWorld, _ linkResponse) {
			if err := w.api.Accounts.(*accounts.Store).Suspend(ctx, w.id(t, "ada")); err != nil {
				t.Fatal(err)
			}
		}, true},
		{"its sender's voice deleted", func(t *testing.T, w linksWorld, _ linkResponse) {
			w.do(http.MethodDelete, "/v1/me/voice", "ada", "")
		}, false},
		{"its sender's account deleted", func(t *testing.T, w linksWorld, _ linkResponse) {
			w.do(http.MethodDelete, "/v1/me", "ada", "")
		}, false},
	} {
		t.Run(tt.name, func(t *testing.T) {
			w := newLinksWorld(t)
			never := send(w.api, http.MethodGet, "/v1/listen/never-made", "", "")
			l := w.link(t, "ada", "hola")
			tt.stop(t, w, l)
			for _, path := range []string{"", "/audio"} {
				rec := send(w.api, http.MethodGet, "/v1/listen/"+l.Token+path, "", "")
				if rec.Code != http.StatusNotFound || rec.Body.String() != never.Body.String() {
					t.Errorf("%q: status %d, body %s; want the answer for one never made", path, rec.Code, rec.Body)
				}
			}
			if kept := len(w.audioKeys()) > 0; kept != tt.keepAudio {
				t.Errorf("its audio is kept: %v, want %v", kept, tt.keepAudio)
			}
		})
	}
}

func TestALinkNeedsASubscriptionAndHasADailyLimit(t *testing.T) {
	w := newLinksWorld(t)
	for range links.MaxPerDay {
		w.link(t, "ada", "hola")
	}
	// Stopping them does not bring more.
	if err := w.api.stopLinks(context.Background(), accounts.User{ID: w.id(t, "ada")}); err != nil {
		t.Fatal(err)
	}
	job := w.spoke(t, w.id(t, "ada"), "una más")
	rec := w.do(http.MethodPost, "/v1/listening-links", "ada", `{"job_id":"`+job+`"}`)
	if rec.Code != http.StatusTooManyRequests || errorCode(rec.Body.Bytes()) != "link_limit_reached" {
		t.Errorf("past the day's limit: status %d, body %s", rec.Code, rec.Body)
	}
	if keys := w.audioKeys(); len(keys) != 0 {
		t.Errorf("the refused link left audio: %v", keys)
	}

	w.api.Billing, w.api.RequireSubscription = &fakeBilling{access: billing.Access{State: billing.StateExpired}}, true
	if rec := w.do(http.MethodPost, "/v1/listening-links", "ada", `{"job_id":"`+job+`"}`); rec.Code != http.StatusPaymentRequired {
		t.Errorf("with no subscription: status %d, want 402", rec.Code)
	}
}

func TestReportingALink(t *testing.T) {
	w := newLinksWorld(t)
	l := w.link(t, "ada", "algo feo")
	report := func(body string) int {
		return send(w.api, http.MethodPost, "/v1/listen/"+l.Token+"/report", "", body).Code
	}
	if got := report(`{"reason":"boring"}`); got != http.StatusBadRequest {
		t.Errorf("an unknown reason: status %d, want 400", got)
	}
	for range 2 { // pressed twice: one report
		if got := report(`{}`); got != http.StatusNoContent {
			t.Errorf("status %d, want 204", got)
		}
	}
	open, err := w.api.Rooms.(*rooms.Store).OpenReports(context.Background())
	if err != nil || len(open) != 1 {
		t.Fatalf("%d open reports (%v), want 1", len(open), err)
	}
	r := open[0]
	if !strings.HasPrefix(r.Reported, "@ada.id") || r.Message == nil || r.Message.Kind != rooms.KindLink || r.Message.Transcript != "algo feo" {
		t.Errorf("report = %+v, message %+v", r, r.Message)
	}
	// Its copy outlives the link.
	w.do(http.MethodDelete, "/v1/listening-links/"+l.ID, "ada", "")
	if keys := w.api.Reports.(*fakeAudio).keys(); len(keys) != 1 || keys[0] != r.Message.AudioKey {
		t.Errorf("report files = %v, want its one copy", keys)
	}
}

func TestExpiredLinksAreSweptWithTheirAudio(t *testing.T) {
	w := newLinksWorld(t)
	w.link(t, "ada", "vieja")
	if _, err := w.db.Exec(context.Background(), `UPDATE listening_links SET expires_at = now()`); err != nil {
		t.Fatal(err)
	}
	fresh := w.link(t, "ada", "nueva")
	ctx, cancel := context.WithCancel(context.Background())
	cancel() // one pass: the sweep runs once before it looks at ctx
	store := w.api.Links.(*links.Store)
	if keys, err := store.TakeExpired(context.Background()); err != nil || len(keys) != 1 {
		t.Fatalf("TakeExpired = %v, %v", keys, err)
	}
	store.Sweep(ctx, w.api.LinkAudio.(*fakeAudio), time.Hour, w.api.Logger)
	if rec := send(w.api, http.MethodGet, "/v1/listen/"+fresh.Token, "", ""); rec.Code != http.StatusOK {
		t.Errorf("the one still working: status %d", rec.Code)
	}
}
