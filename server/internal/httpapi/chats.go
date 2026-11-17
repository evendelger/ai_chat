// Package httpapi — REST API чатов: список, история, удаление.
package httpapi

import (
	"context"
	"errors"
	"log/slog"
	"net/http"

	"github.com/evendelger/ai_chat/server/internal/store"
)

// Store — то, что REST берёт из хранилища. Реализует *store.Store.
type Store interface {
	ListChats(ctx context.Context, clientID string) ([]store.Chat, error)
	GetMessages(ctx context.Context, clientID, chatID string) ([]store.Message, error)
	DeleteChat(ctx context.Context, clientID, chatID string) error
}

// Register вешает REST-эндпоинты на mux. Все они требуют авторизации.
func Register(mux *http.ServeMux, st Store, appToken string) {
	h := &handler{store: st}
	handle := func(pattern string, fn http.HandlerFunc) {
		mux.Handle(pattern, RequireAuth(appToken, fn))
	}
	handle("GET /api/chats", h.listChats)
	handle("GET /api/chats/{id}/messages", h.getMessages)
	handle("DELETE /api/chats/{id}", h.deleteChat)
}

type handler struct {
	store Store
}

// chatDTO — элемент GET /api/chats. Время — unix ms.
type chatDTO struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	UpdatedAt int64  `json:"updated_at"`
}

// messageDTO — элемент GET /api/chats/{id}/messages. Время — unix ms.
type messageDTO struct {
	ID        string `json:"id"`
	Role      string `json:"role"`
	Content   string `json:"content"`
	Status    string `json:"status"`
	CreatedAt int64  `json:"created_at"`
}

func (h *handler) listChats(w http.ResponseWriter, r *http.Request) {
	chats, err := h.store.ListChats(r.Context(), ClientID(r.Context()))
	if err != nil {
		h.fail(w, r, err)
		return
	}
	out := make([]chatDTO, len(chats))
	for i, c := range chats {
		out[i] = chatDTO{ID: c.ID, Title: c.Title, UpdatedAt: c.UpdatedAt.UnixMilli()}
	}
	writeJSON(w, http.StatusOK, out)
}

func (h *handler) getMessages(w http.ResponseWriter, r *http.Request) {
	msgs, err := h.store.GetMessages(r.Context(), ClientID(r.Context()), r.PathValue("id"))
	if err != nil {
		h.fail(w, r, err)
		return
	}
	out := make([]messageDTO, len(msgs))
	for i, m := range msgs {
		out[i] = messageDTO{
			ID:        m.ID,
			Role:      m.Role,
			Content:   m.Content,
			Status:    m.Status,
			CreatedAt: m.CreatedAt.UnixMilli(),
		}
	}
	writeJSON(w, http.StatusOK, out)
}

func (h *handler) deleteChat(w http.ResponseWriter, r *http.Request) {
	if err := h.store.DeleteChat(r.Context(), ClientID(r.Context()), r.PathValue("id")); err != nil {
		h.fail(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, nil)
}

// fail переводит ошибку хранилища в HTTP-ответ.
// Чужой чат и несуществующий неотличимы: оба — 404.
func (h *handler) fail(w http.ResponseWriter, r *http.Request, err error) {
	if errors.Is(err, store.ErrNotFound) {
		writeError(w, http.StatusNotFound, "chat not found")
		return
	}
	slog.Error("rest request failed",
		"method", r.Method, "path", r.URL.Path,
		"client_id", ClientID(r.Context()), "err", err)
	writeError(w, http.StatusInternalServerError, "internal error")
}
