package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"sync/atomic"
	"testing"

	"github.com/evendelger/slot/server/internal/slot"
	"github.com/evendelger/slot/server/internal/store"
)

const (
	testToken   = "secret"
	testInitial = 1000
)

// testMachine: позиция 0 на всех барабанах — три семёрки (×10), 1 — лимоны (0).
func testMachine() *slot.Machine {
	strip := []slot.Symbol{slot.Seven, slot.Lemon}
	return &slot.Machine{
		Strips:   [][]slot.Symbol{strip, strip, strip},
		Paytable: []slot.Pay{{Symbol: slot.Seven, Count: 3, Multiplier: 10}},
		Bets:     []int64{1, 10},
	}
}

// stopRNG останавливает все барабаны на одной позиции, которую задаёт тест.
type stopRNG struct{ stop atomic.Int64 }

func (r *stopRNG) IntN(int) int { return int(r.stop.Load()) }

type env struct {
	srv *httptest.Server
	rng *stopRNG
}

func newEnv(t *testing.T, initial int64) env {
	t.Helper()
	st, err := store.Open(context.Background(), ":memory:", initial)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })

	rng := &stopRNG{}
	mux := http.NewServeMux()
	Register(mux, st, testMachine(), rng, testToken)
	srv := httptest.NewServer(CORS([]string{"http://localhost:5000"}, mux))
	t.Cleanup(srv.Close)
	return env{srv: srv, rng: rng}
}

// response — конверт с сырым data, чтобы разбирать его в нужный тип.
type response struct {
	Success bool            `json:"success"`
	Data    json.RawMessage `json:"data"`
	Code    string          `json:"code"`
	Message string          `json:"message"`
}

type reqOpt func(*http.Request)

func withHeader(k, v string) reqOpt { return func(r *http.Request) { r.Header.Set(k, v) } }

func (e env) do(t *testing.T, method, path, body string, opts ...reqOpt) (*http.Response, response) {
	t.Helper()
	req, err := http.NewRequest(method, e.srv.URL+path, strings.NewReader(body))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Authorization", "Bearer "+testToken)
	req.Header.Set("X-Client-Id", "player")
	for _, o := range opts {
		o(req)
	}
	res, err := e.srv.Client().Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	var out response
	if res.StatusCode != http.StatusNoContent {
		if err := json.NewDecoder(res.Body).Decode(&out); err != nil {
			t.Fatalf("decode %s %s: %v", method, path, err)
		}
	}
	return res, out
}

func (e env) spin(t *testing.T, body string, opts ...reqOpt) (int, response) {
	t.Helper()
	res, out := e.do(t, http.MethodPost, "/api/spins", body, opts...)
	return res.StatusCode, out
}

func decode[T any](t *testing.T, raw json.RawMessage) T {
	t.Helper()
	var v T
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatalf("decode data %s: %v", raw, err)
	}
	return v
}

func (e env) balance(t *testing.T) int64 {
	t.Helper()
	_, out := e.do(t, http.MethodGet, "/api/wallet", "")
	return decode[walletDTO](t, out.Data).Balance
}

func TestAuth(t *testing.T) {
	e := newEnv(t, testInitial)
	if res, out := e.do(t, http.MethodGet, "/api/wallet", "", withHeader("Authorization", "Bearer wrong")); res.StatusCode != http.StatusUnauthorized || out.Code != CodeUnauthorized {
		t.Errorf("wrong token: %d %q, want 401 unauthorized", res.StatusCode, out.Code)
	}
	if res, _ := e.do(t, http.MethodGet, "/api/wallet", "", withHeader("X-Client-Id", "")); res.StatusCode != http.StatusBadRequest {
		t.Errorf("no client id: %d, want 400", res.StatusCode)
	}
}

func TestCORS(t *testing.T) {
	e := newEnv(t, testInitial)
	preflight := func(origin string) *http.Response {
		req, _ := http.NewRequest(http.MethodOptions, e.srv.URL+"/api/spins", nil)
		req.Header.Set("Origin", origin)
		req.Header.Set("Access-Control-Request-Method", "POST")
		req.Header.Set("Access-Control-Request-Headers", "authorization, content-type, x-client-id")
		res, err := e.srv.Client().Do(req)
		if err != nil {
			t.Fatal(err)
		}
		res.Body.Close()
		return res
	}

	res := preflight("http://localhost:5000")
	if res.StatusCode != http.StatusNoContent ||
		res.Header.Get("Access-Control-Allow-Origin") != "http://localhost:5000" ||
		!strings.Contains(res.Header.Get("Access-Control-Allow-Headers"), "Authorization") {
		t.Errorf("allowed preflight: %d %v", res.StatusCode, res.Header)
	}
	if res := preflight("https://evil.example"); res.Header.Get("Access-Control-Allow-Origin") != "" {
		t.Errorf("foreign origin got Access-Control-Allow-Origin: %v", res.Header)
	}

	// Обычный запрос из браузера тоже получает заголовок, иначе ответ не дойдёт до страницы.
	r, _ := e.do(t, http.MethodGet, "/api/wallet", "", withHeader("Origin", "http://localhost:5000"))
	if r.Header.Get("Access-Control-Allow-Origin") != "http://localhost:5000" {
		t.Errorf("GET from allowed origin: no Access-Control-Allow-Origin")
	}
}

func TestGetSlot(t *testing.T) {
	e := newEnv(t, testInitial)
	_, out := e.do(t, http.MethodGet, "/api/slot", "")
	got := decode[slotDTO](t, out.Data)
	m := testMachine()
	if len(got.Strips) != 3 || !slices.Equal(got.Strips[0], m.Strips[0]) ||
		!slices.Equal(got.Bets, m.Bets) || !slices.Equal(got.Paytable, m.Paytable) {
		t.Errorf("slot = %+v", got)
	}
}

func TestWalletAndReset(t *testing.T) {
	e := newEnv(t, testInitial)
	if b := e.balance(t); b != testInitial {
		t.Fatalf("initial balance = %d, want %d", b, testInitial)
	}
	e.rng.stop.Store(1)
	e.spin(t, `{"id":"s1","bet":10}`)
	_, out := e.do(t, http.MethodPost, "/api/wallet/reset", "")
	if b := decode[walletDTO](t, out.Data).Balance; b != testInitial {
		t.Errorf("reset returned %d, want %d", b, testInitial)
	}
	if b := e.balance(t); b != testInitial {
		t.Errorf("balance after reset = %d, want %d", b, testInitial)
	}
}

func TestSpinWin(t *testing.T) {
	e := newEnv(t, testInitial)
	e.rng.stop.Store(0)
	status, out := e.spin(t, `{"id":"s1","bet":10}`)
	if status != http.StatusOK {
		t.Fatalf("status %d: %+v", status, out)
	}
	got := decode[spinDTO](t, out.Data)
	want := spinDTO{ID: "s1", Bet: 10, Stops: []int{0, 0, 0}, Symbols: []string{"seven", "seven", "seven"}, Win: 100, Balance: testInitial - 10 + 100}
	if got.ID != want.ID || got.Bet != want.Bet || !slices.Equal(got.Stops, want.Stops) ||
		!slices.Equal(got.Symbols, want.Symbols) || got.Win != want.Win || got.Balance != want.Balance {
		t.Errorf("spin = %+v, want %+v", got, want)
	}
}

func TestSpinLoseSendsZeroWin(t *testing.T) {
	e := newEnv(t, testInitial)
	e.rng.stop.Store(1)
	_, out := e.spin(t, `{"id":"s1","bet":10}`)
	// Нулевой выигрыш приходит явно, а не пропадает из JSON.
	if !strings.Contains(string(out.Data), `"win":0`) {
		t.Errorf("data %s has no \"win\":0", out.Data)
	}
	if got := decode[spinDTO](t, out.Data); got.Balance != testInitial-10 {
		t.Errorf("balance = %d, want %d", got.Balance, testInitial-10)
	}
}

func TestSpinReplay(t *testing.T) {
	e := newEnv(t, testInitial)
	e.rng.stop.Store(1)
	_, first := e.spin(t, `{"id":"s1","bet":10}`)

	// Повтор после «обрыва сети»: RNG дал бы выигрыш, но вернуться должен первый результат.
	e.rng.stop.Store(0)
	status, again := e.spin(t, `{"id":"s1","bet":10}`)
	if status != http.StatusOK || string(again.Data) != string(first.Data) {
		t.Errorf("replay: %d %s, want 200 %s", status, again.Data, first.Data)
	}
	if b := e.balance(t); b != testInitial-10 {
		t.Errorf("balance = %d, want %d: bet charged twice", b, testInitial-10)
	}
}

func TestSpinErrors(t *testing.T) {
	tests := []struct {
		name    string
		initial int64
		before  string // спин перед проверяемым
		body    string
		status  int
		code    string
	}{
		{"invalid json", testInitial, "", `{"id":`, http.StatusBadRequest, CodeBadRequest},
		{"no id", testInitial, "", `{"bet":10}`, http.StatusBadRequest, CodeBadRequest},
		{"long id", testInitial, "", `{"id":"` + strings.Repeat("x", 129) + `","bet":10}`, http.StatusBadRequest, CodeBadRequest},
		{"bet not allowed", testInitial, "", `{"id":"s1","bet":5}`, http.StatusBadRequest, CodeBadRequest},
		{"negative bet", testInitial, "", `{"id":"s1","bet":-10}`, http.StatusBadRequest, CodeBadRequest},
		{"insufficient funds", 5, "", `{"id":"s1","bet":10}`, http.StatusConflict, CodeInsufficientFunds},
		{"same id, other bet", testInitial, `{"id":"s1","bet":10}`, `{"id":"s1","bet":1}`, http.StatusUnprocessableEntity, CodeIDConflict},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newEnv(t, tt.initial)
			e.rng.stop.Store(1)
			if tt.before != "" {
				e.spin(t, tt.before)
			}
			before := e.balance(t)
			status, out := e.spin(t, tt.body)
			if status != tt.status || out.Code != tt.code || out.Success {
				t.Errorf("got %d %q (%s), want %d %q", status, out.Code, out.Message, tt.status, tt.code)
			}
			if b := e.balance(t); b != before {
				t.Errorf("balance changed %d → %d on rejected spin", before, b)
			}
		})
	}
}
