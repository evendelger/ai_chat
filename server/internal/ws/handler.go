// Package ws принимает WebSocket-подключения на /ws и запускает chat.Session.
package ws

import (
	"context"
	"log/slog"
	"net/http"
	"sync"

	"github.com/gorilla/websocket"

	"github.com/evendelger/ai_chat/server/internal/chat"
	"github.com/evendelger/ai_chat/server/internal/httpapi"
	"github.com/evendelger/ai_chat/server/internal/llm"
)

// Handler делает upgrade и держит сессию до закрытия соединения.
// Авторизацию проверяет httpapi.RequireAuth снаружи — до upgrade,
// пока ещё можно ответить обычным HTTP 401.
type Handler struct {
	provider llm.Provider
	store    chat.Store
	upgrader websocket.Upgrader
	sessions sync.WaitGroup
}

// NewHandler создаёт обработчик /ws.
func NewHandler(provider llm.Provider, st chat.Store) *Handler {
	return &Handler{
		provider: provider,
		store:    st,
		upgrader: websocket.Upgrader{
			// Мобильный клиент не шлёт Origin, а браузерного клиента нет:
			// защиту даёт токен, а не проверка Origin.
			CheckOrigin: func(*http.Request) bool { return true },
		},
	}
}

func (h *Handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	// Add до Upgrade: пока запрос не захвачен (hijack), его ждёт srv.Shutdown,
	// поэтому Add гарантированно случится раньше Wait в main.
	h.sessions.Add(1)
	defer h.sessions.Done()

	clientID := httpapi.ClientID(r.Context())
	log := slog.With("client_id", clientID, "remote", r.RemoteAddr)

	conn, err := h.upgrader.Upgrade(w, r, nil)
	if err != nil {
		// Upgrade уже ответил клиенту HTTP-ошибкой.
		log.Info("ws upgrade failed", "err", err)
		return
	}

	log.Info("ws connected")
	// r.Context() отменится при остановке сервера (BaseContext в main).
	chat.NewSession(r.Context(), conn, h.provider, h.store, clientID, log).Run()
	log.Info("ws disconnected")
}

// Wait ждёт закрытия всех сессий, но не дольше ctx.
// srv.Shutdown не ждёт WebSocket-соединения после upgrade,
// а закрывать БД, пока генерации сохраняют ответы, нельзя.
func (h *Handler) Wait(ctx context.Context) error {
	done := make(chan struct{})
	go func() {
		h.sessions.Wait()
		close(done)
	}()
	select {
	case <-done:
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}
