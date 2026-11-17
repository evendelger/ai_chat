package httpapi

import (
	"encoding/json"
	"log/slog"
	"net/http"
)

// envelope — конверт ответа, который понимает ApiResponse<T> из client_api:
// {"success": true, "data": …} или {"success": false, "message": "…"}.
type envelope struct {
	Success bool   `json:"success"`
	Data    any    `json:"data,omitzero"` // omitzero, а не omitempty: пустой список должен уйти как []
	Message string `json:"message,omitempty"`
}

// writeJSON отдаёт успешный ответ с data в конверте.
func writeJSON(w http.ResponseWriter, status int, data any) {
	write(w, status, envelope{Success: true, Data: data})
}

// writeError отдаёт ошибку в конверте.
func writeError(w http.ResponseWriter, status int, message string) {
	write(w, status, envelope{Message: message})
}

func write(w http.ResponseWriter, status int, body envelope) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(body); err != nil {
		// Заголовок уже ушёл, остаётся только залогировать.
		slog.Warn("write response", "err", err)
	}
}
