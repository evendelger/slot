// Package httpapi — REST API слота: описание слота, баланс, спин.
package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"

	"github.com/evendelger/slot/server/internal/slot"
	"github.com/evendelger/slot/server/internal/store"
)

const (
	maxSpinBody = 1 << 10 // {"id": "...", "bet": 10} — с запасом
	maxSpinID   = 128
)

// Store — то, что API берёт из хранилища. Реализует *store.Store.
type Store interface {
	Balance(ctx context.Context, clientID string) (int64, error)
	ResetBalance(ctx context.Context, clientID string) (int64, error)
	PlaceSpin(ctx context.Context, clientID string, in store.NewSpin) (store.Spin, bool, error)
}

// Register вешает эндпоинты на mux. Все они требуют авторизации.
func Register(mux *http.ServeMux, st Store, m *slot.Machine, rng slot.RNG, appToken string) {
	h := &handler{store: st, machine: m, rng: rng}
	handle := func(pattern string, fn http.HandlerFunc) {
		mux.Handle(pattern, RequireAuth(appToken, fn))
	}
	handle("GET /api/slot", h.getSlot)
	handle("GET /api/wallet", h.getWallet)
	handle("POST /api/wallet/reset", h.resetWallet)
	handle("POST /api/spins", h.spin)
}

type handler struct {
	store   Store
	machine *slot.Machine
	rng     slot.RNG
}

// slotDTO — GET /api/slot. Ленты нужны клиенту, чтобы остановить барабаны
// ровно на stops; таблица выплат — чтобы её показать. Сервер — единственный
// источник: таблицу можно перенастроить без обновления клиента.
type slotDTO struct {
	Strips   [][]slot.Symbol `json:"strips"`
	Paytable []slot.Pay      `json:"paytable"`
	Bets     []int64         `json:"bets"`
}

type walletDTO struct {
	Balance int64 `json:"balance"`
}

type spinRequest struct {
	ID  string `json:"id"`  // UUID от клиента, ключ идемпотентности
	Bet int64  `json:"bet"` // одна из slotDTO.Bets
}

// spinDTO — ответ POST /api/spins. Без omitempty: "win": 0 и "balance": 0
// должны дойти до клиента.
type spinDTO struct {
	ID      string   `json:"id"`
	Bet     int64    `json:"bet"`
	Stops   []int    `json:"stops"`
	Symbols []string `json:"symbols"`
	Win     int64    `json:"win"`
	Balance int64    `json:"balance"`
}

func (h *handler) getSlot(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, slotDTO{
		Strips:   h.machine.Strips,
		Paytable: h.machine.Paytable,
		Bets:     h.machine.Bets,
	})
}

func (h *handler) getWallet(w http.ResponseWriter, r *http.Request) {
	balance, err := h.store.Balance(r.Context(), ClientID(r.Context()))
	if err != nil {
		h.fail(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, walletDTO{Balance: balance})
}

func (h *handler) resetWallet(w http.ResponseWriter, r *http.Request) {
	balance, err := h.store.ResetBalance(r.Context(), ClientID(r.Context()))
	if err != nil {
		h.fail(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, walletDTO{Balance: balance})
}

// spin — сервер решает исход, клиент только анимирует. Повтор запроса
// с тем же id возвращает тот же результат и не списывает ставку второй раз.
//
// Если клиент оборвёт запрос посреди транзакции, она откатится целиком
// или успеет закоммититься — в обоих случаях повтор с тем же id даст
// согласованный результат.
func (h *handler) spin(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, maxSpinBody)
	var req spinRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, http.StatusBadRequest, CodeBadRequest, "invalid json")
		return
	}
	if req.ID == "" || len(req.ID) > maxSpinID {
		writeError(w, http.StatusBadRequest, CodeBadRequest, "id is required (max 128 chars)")
		return
	}
	if !h.machine.ValidBet(req.Bet) {
		writeError(w, http.StatusBadRequest, CodeBadRequest, fmt.Sprintf("bet must be one of %v", h.machine.Bets))
		return
	}

	// Исход выбирается до транзакции: RNG быстрый, а транзакция держит
	// блокировку записи. При повторе id результат просто не используется.
	out := h.machine.Spin(h.rng)
	symbols := make([]string, len(out.Symbols))
	for i, s := range out.Symbols {
		symbols[i] = string(s)
	}

	clientID := ClientID(r.Context())
	sp, replayed, err := h.store.PlaceSpin(r.Context(), clientID, store.NewSpin{
		ID:      req.ID,
		Bet:     req.Bet,
		Stops:   out.Stops,
		Symbols: symbols,
		Win:     req.Bet * out.Multiplier,
	})
	switch {
	case errors.Is(err, store.ErrInsufficientFunds):
		writeError(w, http.StatusConflict, CodeInsufficientFunds, "insufficient funds")
		return
	case errors.Is(err, store.ErrIDConflict):
		// 422, как в черновике IETF Idempotency-Key: ключ тот же, тело другое.
		writeError(w, http.StatusUnprocessableEntity, CodeIDConflict, "spin id already used with a different bet")
		return
	case err != nil:
		h.fail(w, r, err)
		return
	}

	slog.Info("spin",
		"client_id", clientID, "spin_id", sp.ID, "bet", sp.Bet,
		"stops", sp.Stops, "win", sp.Win, "balance", sp.Balance, "replayed", replayed)
	writeJSON(w, http.StatusOK, spinDTO{
		ID:      sp.ID,
		Bet:     sp.Bet,
		Stops:   sp.Stops,
		Symbols: sp.Symbols,
		Win:     sp.Win,
		Balance: sp.Balance,
	})
}

// fail отвечает 500 на непредвиденную ошибку хранилища.
func (h *handler) fail(w http.ResponseWriter, r *http.Request, err error) {
	slog.Error("request failed",
		"method", r.Method, "path", r.URL.Path,
		"client_id", ClientID(r.Context()), "err", err)
	writeError(w, http.StatusInternalServerError, CodeInternal, "internal error")
}
