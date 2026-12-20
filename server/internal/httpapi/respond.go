package httpapi

import (
	"encoding/json"
	"log/slog"
	"net/http"
)

// Коды ошибок в поле code. Клиент показывает текст по коду,
// message нужен только для отладки.
const (
	CodeBadRequest        = "bad_request"
	CodeUnauthorized      = "unauthorized"
	CodeInsufficientFunds = "insufficient_funds"
	CodeIDConflict        = "id_conflict"
	CodeInternal          = "internal"
)

// envelope — конверт ответа, как в ai_chat:
// {"success": true, "data": …} или {"success": false, "code": "…", "message": "…"}.
type envelope struct {
	Success bool   `json:"success"`
	Data    any    `json:"data,omitzero"`
	Code    string `json:"code,omitempty"`
	Message string `json:"message,omitempty"`
}

// writeJSON отдаёт успешный ответ с data в конверте.
func writeJSON(w http.ResponseWriter, status int, data any) {
	write(w, status, envelope{Success: true, Data: data})
}

// writeError отдаёт ошибку в конверте.
func writeError(w http.ResponseWriter, status int, code, message string) {
	write(w, status, envelope{Code: code, Message: message})
}

func write(w http.ResponseWriter, status int, body envelope) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(body); err != nil {
		// Заголовок уже ушёл, остаётся только залогировать.
		slog.Warn("write response", "err", err)
	}
}
