package store

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"sync"
	"testing"
)

const initial = 1000

func open(t *testing.T, path string) *Store {
	t.Helper()
	st, err := Open(context.Background(), path, initial)
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st
}

func balance(t *testing.T, st *Store, clientID string) int64 {
	t.Helper()
	b, err := st.Balance(context.Background(), clientID)
	if err != nil {
		t.Fatalf("Balance: %v", err)
	}
	return b
}

func spin(id string, bet, win int64) NewSpin {
	return NewSpin{ID: id, Bet: bet, Win: win, Stops: []int{4, 11, 2}, Symbols: []string{"cherry", "cherry", "bell"}}
}

func TestBalanceCreatesWallet(t *testing.T) {
	st := open(t, ":memory:")
	if got := balance(t, st, "a"); got != initial {
		t.Errorf("balance = %d, want %d", got, initial)
	}
}

func TestPlaceSpin(t *testing.T) {
	st := open(t, ":memory:")
	ctx := context.Background()

	sp, replayed, err := st.PlaceSpin(ctx, "a", spin("s1", 10, 50))
	if err != nil {
		t.Fatal(err)
	}
	if replayed {
		t.Error("first spin reported as replayed")
	}
	if sp.Balance != initial-10+50 {
		t.Errorf("balance after spin = %d, want %d", sp.Balance, initial-10+50)
	}
	if got := balance(t, st, "a"); got != sp.Balance {
		t.Errorf("stored balance = %d, want %d", got, sp.Balance)
	}
}

func TestPlaceSpinReplay(t *testing.T) {
	st := open(t, ":memory:")
	ctx := context.Background()

	first, _, err := st.PlaceSpin(ctx, "a", spin("s1", 10, 0))
	if err != nil {
		t.Fatal(err)
	}
	// Повтор с тем же id: слот сыграл бы другой результат, но вернуться должен первый.
	retry := spin("s1", 10, 300)
	retry.Stops = []int{0, 0, 0}
	got, replayed, err := st.PlaceSpin(ctx, "a", retry)
	if err != nil {
		t.Fatal(err)
	}
	if !replayed {
		t.Error("retry not reported as replayed")
	}
	if got.Win != first.Win || got.Balance != first.Balance || !slices.Equal(got.Stops, first.Stops) ||
		!slices.Equal(got.Symbols, first.Symbols) || !got.CreatedAt.Equal(first.CreatedAt) {
		t.Errorf("replay = %+v, want %+v", got, first)
	}
	if b := balance(t, st, "a"); b != initial-10 {
		t.Errorf("balance = %d, want %d: bet charged twice", b, initial-10)
	}
}

func TestPlaceSpinIDConflict(t *testing.T) {
	st := open(t, ":memory:")
	ctx := context.Background()
	if _, _, err := st.PlaceSpin(ctx, "a", spin("s1", 10, 0)); err != nil {
		t.Fatal(err)
	}
	if _, _, err := st.PlaceSpin(ctx, "a", spin("s1", 50, 0)); !errors.Is(err, ErrIDConflict) {
		t.Errorf("err = %v, want ErrIDConflict", err)
	}
}

func TestPlaceSpinInsufficientFunds(t *testing.T) {
	st := open(t, ":memory:")
	ctx := context.Background()
	if _, _, err := st.PlaceSpin(ctx, "a", spin("s1", initial, 0)); err != nil {
		t.Fatal(err)
	}
	if _, _, err := st.PlaceSpin(ctx, "a", spin("s2", 1, 100)); !errors.Is(err, ErrInsufficientFunds) {
		t.Fatalf("err = %v, want ErrInsufficientFunds", err)
	}
	// Отклонённый спин не записан: тот же id после пополнения играется заново.
	if _, err := st.ResetBalance(ctx, "a"); err != nil {
		t.Fatal(err)
	}
	if _, replayed, err := st.PlaceSpin(ctx, "a", spin("s2", 1, 0)); err != nil || replayed {
		t.Errorf("spin after reset: replayed = %v, err = %v; want a new spin", replayed, err)
	}
}

func TestSpinIDsArePerClient(t *testing.T) {
	st := open(t, ":memory:")
	ctx := context.Background()
	for _, client := range []string{"a", "b"} {
		_, replayed, err := st.PlaceSpin(ctx, client, spin("same", 10, 0))
		if err != nil || replayed {
			t.Errorf("client %s: replayed = %v, err = %v; want a new spin", client, replayed, err)
		}
	}
}

func TestResetBalance(t *testing.T) {
	st := open(t, ":memory:")
	ctx := context.Background()
	if _, _, err := st.PlaceSpin(ctx, "a", spin("s1", 50, 0)); err != nil {
		t.Fatal(err)
	}
	if got, err := st.ResetBalance(ctx, "a"); err != nil || got != initial {
		t.Errorf("ResetBalance = %d, %v; want %d", got, err, initial)
	}
	if got := balance(t, st, "a"); got != initial {
		t.Errorf("balance = %d, want %d", got, initial)
	}
}

// TestConcurrentSpins — параллельные запросы одного клиента на файловой базе
// с пулом соединений: баланс сходится, повторы одного id списывают один раз.
func TestConcurrentSpins(t *testing.T) {
	st := open(t, filepath.Join(t.TempDir(), "slot.db"))
	ctx := context.Background()

	const unique, dups = 40, 20
	var wg sync.WaitGroup
	errs := make(chan error, unique+dups)
	for i := range unique {
		wg.Go(func() {
			_, _, err := st.PlaceSpin(ctx, "a", spin(fmt.Sprintf("u%d", i), 10, 5))
			errs <- err
		})
	}
	for range dups {
		wg.Go(func() {
			_, _, err := st.PlaceSpin(ctx, "a", spin("dup", 10, 0))
			errs <- err
		})
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Fatal(err)
		}
	}

	want := int64(initial - unique*5 - 10) // u*: −10 +5 каждый; dup: −10 один раз
	if got := balance(t, st, "a"); got != want {
		t.Errorf("balance = %d, want %d", got, want)
	}
}
