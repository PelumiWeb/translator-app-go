package api

import (
	"context"
	"encoding/json"
	"net/http"
	"sync"
	"testing"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/billing"
	"github.com/PelumiWeb/translator-app-go/server/internal/rooms"
)

// newDuoAPI is a rooms world where a subscription is required and ada pays
// for a Duo plan, with the real billing store. Everyone's free week is over.
func newDuoAPI(t *testing.T) (roomsWorld, *billing.Store) {
	t.Helper()
	w := newRoomsWorld(t, map[string]string{"ada": "en", "rosa": "es", "bola": "yo"})
	store := billing.NewStore(w.db)
	w.api.Billing, w.api.RequireSubscription = &billing.Service{Store: store}, true
	w.api.MonthLimits, w.api.DuoMonthLimits = rooms.Limits{Texts: 1}, rooms.Limits{Texts: 3}
	if _, err := w.db.Exec(context.Background(), `UPDATE users SET free_week_started_at = '2026-01-01'`); err != nil {
		t.Fatal(err)
	}
	ada, err := w.api.Accounts.UserForToken(context.Background(), w.tokens["ada"])
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	if err := store.Record(context.Background(), ada.ID, billing.Transaction{
		TransactionID: "t1", OriginalTransactionID: "t1", ProductID: billing.ProductDuo, Environment: billing.EnvSandbox,
		PurchaseDate: billing.Millis(now.Add(-time.Hour).UnixMilli()), ExpiresDate: billing.Millis(now.Add(30 * 24 * time.Hour).UnixMilli()),
	}, nil); err != nil {
		t.Fatal(err)
	}
	return w, store
}

func (w roomsWorld) duo(t *testing.T, method, path, who, body string, status int) duoResponse {
	t.Helper()
	rec := w.do(method, path, who, body)
	if rec.Code != status {
		t.Fatalf("%s %s by %s: status %d, body %s; want %d", method, path, who, rec.Code, rec.Body, status)
	}
	var d duoResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &d); err != nil {
		t.Fatal(err)
	}
	return d
}

func TestTwoPeopleShareOneMonth(t *testing.T) {
	w, _ := newDuoAPI(t)
	room := w.open(t, "ada", "rosa")
	send := func(who string) int {
		return serve(w.api, jsonRequest(http.MethodPost, "/v1/rooms/"+room+"/messages", w.tokens[who], `{"text":"hola"}`)).Code
	}
	if got := send("rosa"); got != http.StatusPaymentRequired {
		t.Fatalf("rosa before she joins: status %d, want 402", got)
	}
	w.duo(t, http.MethodPost, "/v1/me/duo/seat", "ada", `{"handle":"@rosa.id"}`, http.StatusCreated)
	invited := w.duo(t, http.MethodGet, "/v1/me/duo", "rosa", "", http.StatusOK)
	if len(invited.Invitations) != 1 || invited.Invitations[0].From.Handle != "ada.id" {
		t.Fatalf("rosa's invitations = %+v", invited)
	}
	joined := w.duo(t, http.MethodPost, "/v1/me/duo/invitations/"+invited.Invitations[0].ID+"/accept", "rosa", "", http.StatusOK)
	if joined.Role != "member" || !joined.Joined || joined.With == nil || joined.With.Handle != "ada.id" {
		t.Errorf("rosa, joined = %+v", joined)
	}

	// Eight at once, by both, on a month of three.
	var sent, refused int
	var mu sync.Mutex
	var all sync.WaitGroup
	for i := range 8 {
		who := []string{"ada", "rosa"}[i%2]
		all.Go(func() {
			got := send(who)
			mu.Lock()
			defer mu.Unlock()
			switch got {
			case http.StatusCreated:
				sent++
			case http.StatusTooManyRequests:
				refused++
			}
		})
	}
	all.Wait()
	if sent != 3 || refused != 5 {
		t.Errorf("sent %d and refused %d, want 3 and 5", sent, refused)
	}

	// Both see the same use, and only the payer sees when it renews.
	for _, who := range []string{"ada", "rosa"} {
		var got subscriptionResponse
		if err := json.Unmarshal(w.do(http.MethodGet, "/v1/me/subscription", who, "").Body.Bytes(), &got); err != nil {
			t.Fatal(err)
		}
		guest := who == "rosa"
		if got.State != "active" || got.Plan != "duo" || got.Guest != guest || (got.Until == nil) != guest ||
			got.Usage == nil || got.Usage.Texts != 3 || got.Usage.TextsLimit != 3 {
			t.Errorf("%s: %+v, usage %+v", who, got, got.Usage)
		}
	}
}

func TestBlockingOrDeletingEndsTheSeat(t *testing.T) {
	for name, end := range map[string]func(w roomsWorld, id func(string) string){
		"the payer blocks": func(w roomsWorld, id func(string) string) {
			w.do(http.MethodPost, "/v1/blocks", "ada", `{"user_id":"`+id("rosa")+`"}`)
		},
		"the member blocks": func(w roomsWorld, id func(string) string) {
			w.do(http.MethodPost, "/v1/blocks", "rosa", `{"user_id":"`+id("ada")+`"}`)
		},
		"the payer's account":  func(w roomsWorld, _ func(string) string) { w.do(http.MethodDelete, "/v1/me", "ada", "") },
		"the member's account": func(w roomsWorld, _ func(string) string) { w.do(http.MethodDelete, "/v1/me", "rosa", "") },
		"the member leaves":    func(w roomsWorld, _ func(string) string) { w.do(http.MethodDelete, "/v1/me/duo/seat", "rosa", "") },
	} {
		t.Run(name, func(t *testing.T) {
			w, _ := newDuoAPI(t)
			ids := map[string]string{}
			for who, token := range w.tokens {
				user, err := w.api.Accounts.UserForToken(context.Background(), token)
				if err != nil {
					t.Fatal(err)
				}
				ids[who] = user.ID
			}
			w.duo(t, http.MethodPost, "/v1/me/duo/seat", "ada", `{"handle":"rosa.id"}`, http.StatusCreated)
			i := w.duo(t, http.MethodGet, "/v1/me/duo", "rosa", "", http.StatusOK).Invitations[0].ID
			w.duo(t, http.MethodPost, "/v1/me/duo/invitations/"+i+"/accept", "rosa", "", http.StatusOK)

			end(w, func(who string) string { return ids[who] })

			if rec := w.do(http.MethodGet, "/v1/me/duo", "ada", ""); rec.Code == http.StatusOK {
				var d duoResponse
				if err := json.Unmarshal(rec.Body.Bytes(), &d); err != nil || d.With != nil {
					t.Errorf("ada still shares with %+v (%v)", d.With, err)
				}
			}
			if rec := w.do(http.MethodGet, "/v1/me/duo", "rosa", ""); rec.Code == http.StatusOK {
				var d duoResponse
				if err := json.Unmarshal(rec.Body.Bytes(), &d); err != nil || d.Role != "" {
					t.Errorf("rosa is still a %q (%v)", d.Role, err)
				}
			}
		})
	}
}

func TestInvitingSaysWhyNot(t *testing.T) {
	w, _ := newDuoAPI(t)
	w.do(http.MethodPost, "/v1/blocks", "bola", `{"user_id":"`+func() string {
		u, _ := w.api.Accounts.UserForToken(context.Background(), w.tokens["ada"])
		return u.ID
	}()+`"}`)
	for _, tt := range []struct {
		who, handle, code string
		status            int
	}{
		{"rosa", "ada.id", "duo_required", http.StatusPaymentRequired},
		{"ada", "ada.id", "cannot_invite_self", http.StatusBadRequest},
		{"ada", "nobody.id", "user_not_found", http.StatusNotFound},
		{"ada", "bola.id", "user_not_found", http.StatusNotFound}, // who blocked her: she is not told
	} {
		rec := w.do(http.MethodPost, "/v1/me/duo/seat", tt.who, `{"handle":"`+tt.handle+`"}`)
		if rec.Code != tt.status || errorCode(rec.Body.Bytes()) != tt.code {
			t.Errorf("%s inviting %s: status %d, body %s; want %d %s", tt.who, tt.handle, rec.Code, rec.Body, tt.status, tt.code)
		}
	}
}
