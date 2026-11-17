package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/evendelger/ai_chat/server/internal/store"
)

const testToken = "secret"

func newTestServer(t *testing.T, st Store) *httptest.Server {
	t.Helper()
	mux := http.NewServeMux()
	Register(mux, st, testToken)
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return srv
}

func openStore(t *testing.T) *store.Store {
	t.Helper()
	st, err := store.Open(context.Background(), ":memory:")
	if err != nil {
		t.Fatalf("store.Open: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st
}

// response — конверт с сырым data, чтобы разбирать его в нужный тип.
type response struct {
	Success bool            `json:"success"`
	Data    json.RawMessage `json:"data"`
	Message string          `json:"message"`
}

func do(t *testing.T, srv *httptest.Server, method, path, token, clientID string) (int, response) {
	t.Helper()
	req, err := http.NewRequest(method, srv.URL+path, nil)
	if err != nil {
		t.Fatal(err)
	}
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	if clientID != "" {
		req.Header.Set("X-Client-Id", clientID)
	}
	res, err := srv.Client().Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()

	if ct := res.Header.Get("Content-Type"); !strings.HasPrefix(ct, "application/json") {
		t.Fatalf("%s %s: Content-Type = %q, want application/json", method, path, ct)
	}
	var body response
	if err := json.NewDecoder(res.Body).Decode(&body); err != nil {
		t.Fatalf("%s %s: decode body: %v", method, path, err)
	}
	return res.StatusCode, body
}

func TestAuth(t *testing.T) {
	srv := newTestServer(t, openStore(t))
	tests := []struct {
		name, token, clientID string
		wantStatus            int
	}{
		{"no token", "", "c1", http.StatusUnauthorized},
		{"wrong token", "nope", "c1", http.StatusUnauthorized},
		{"no client id", testToken, "", http.StatusBadRequest},
		{"too long client id", testToken, strings.Repeat("x", maxClientIDLen+1), http.StatusBadRequest},
		{"ok", testToken, "c1", http.StatusOK},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			status, body := do(t, srv, http.MethodGet, "/api/chats", tt.token, tt.clientID)
			if status != tt.wantStatus {
				t.Fatalf("status = %d, want %d (%+v)", status, tt.wantStatus, body)
			}
			if body.Success != (status == http.StatusOK) {
				t.Errorf("success = %v for status %d", body.Success, status)
			}
			if !body.Success && body.Message == "" {
				t.Error("error response without message")
			}
		})
	}
}

func TestListChats(t *testing.T) {
	st := openStore(t)
	srv := newTestServer(t, st)
	ctx := context.Background()

	// Пустой список — [], а не null и не пропущенное поле.
	status, body := do(t, srv, http.MethodGet, "/api/chats", testToken, "c1")
	if status != http.StatusOK || string(body.Data) != "[]" {
		t.Fatalf("empty list: status %d, data %s; want 200, []", status, body.Data)
	}

	chat, _ := st.CreateChat(ctx, "c1", "Привет")
	_, _ = st.CreateChat(ctx, "c2", "чужой")

	status, body = do(t, srv, http.MethodGet, "/api/chats", testToken, "c1")
	if status != http.StatusOK {
		t.Fatalf("status = %d", status)
	}
	var chats []map[string]any
	if err := json.Unmarshal(body.Data, &chats); err != nil {
		t.Fatal(err)
	}
	if len(chats) != 1 {
		t.Fatalf("got %d chats, want 1: %s", len(chats), body.Data)
	}
	got := chats[0]
	if got["id"] != chat.ID || got["title"] != "Привет" || got["updated_at"] != float64(chat.UpdatedAt.UnixMilli()) {
		t.Errorf("chat = %v", got)
	}
}

func TestGetMessages(t *testing.T) {
	st := openStore(t)
	srv := newTestServer(t, st)
	ctx := context.Background()

	chat, _ := st.CreateChat(ctx, "c1", "t")
	aID, err := st.BeginTurn(ctx, "c1", chat.ID, "u1", "привет")
	if err != nil {
		t.Fatal(err)
	}
	_ = st.FinishMessage(ctx, aID, "частично", store.StatusCancelled)

	status, body := do(t, srv, http.MethodGet, "/api/chats/"+chat.ID+"/messages", testToken, "c1")
	if status != http.StatusOK {
		t.Fatalf("status = %d (%+v)", status, body)
	}
	var msgs []messageDTO
	if err := json.Unmarshal(body.Data, &msgs); err != nil {
		t.Fatal(err)
	}
	if len(msgs) != 2 {
		t.Fatalf("got %d messages, want 2", len(msgs))
	}
	if m := msgs[0]; m.ID != "u1" || m.Role != "user" || m.Content != "привет" || m.Status != "complete" || m.CreatedAt == 0 {
		t.Errorf("user msg = %+v", m)
	}
	if m := msgs[1]; m.ID != aID || m.Role != "assistant" || m.Content != "частично" || m.Status != "cancelled" {
		t.Errorf("assistant msg = %+v", m)
	}

	// Чужой и несуществующий чат — одинаковый 404.
	for _, tc := range []struct{ client, chat string }{{"c2", chat.ID}, {"c1", "missing"}} {
		status, body := do(t, srv, http.MethodGet, "/api/chats/"+tc.chat+"/messages", testToken, tc.client)
		if status != http.StatusNotFound || body.Success {
			t.Errorf("client %s chat %s: status %d, body %+v; want 404", tc.client, tc.chat, status, body)
		}
	}
}

func TestDeleteChat(t *testing.T) {
	st := openStore(t)
	srv := newTestServer(t, st)
	chat, _ := st.CreateChat(context.Background(), "c1", "t")

	if status, _ := do(t, srv, http.MethodDelete, "/api/chats/"+chat.ID, testToken, "c2"); status != http.StatusNotFound {
		t.Fatalf("foreign delete status = %d, want 404", status)
	}
	status, body := do(t, srv, http.MethodDelete, "/api/chats/"+chat.ID, testToken, "c1")
	if status != http.StatusOK || !body.Success || body.Data != nil {
		t.Fatalf("delete: status %d, body %+v; want 200 success without data", status, body)
	}
	if status, _ := do(t, srv, http.MethodDelete, "/api/chats/"+chat.ID, testToken, "c1"); status != http.StatusNotFound {
		t.Fatalf("second delete status = %d, want 404", status)
	}
}

// brokenStore падает на любом запросе — проверка ответа 500.
type brokenStore struct{}

var errBroken = errors.New("disk on fire")

func (brokenStore) ListChats(context.Context, string) ([]store.Chat, error) { return nil, errBroken }
func (brokenStore) GetMessages(context.Context, string, string) ([]store.Message, error) {
	return nil, errBroken
}
func (brokenStore) DeleteChat(context.Context, string, string) error { return errBroken }

func TestInternalErrorHidesDetails(t *testing.T) {
	srv := newTestServer(t, brokenStore{})
	status, body := do(t, srv, http.MethodGet, "/api/chats", testToken, "c1")
	if status != http.StatusInternalServerError {
		t.Fatalf("status = %d, want 500", status)
	}
	if strings.Contains(body.Message, errBroken.Error()) {
		t.Errorf("internal error leaked to client: %q", body.Message)
	}
}
