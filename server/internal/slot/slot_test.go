package slot

import (
	"slices"
	"testing"
)

// tiny — маленький слот, на котором результат легко посчитать в уме.
func tiny() *Machine {
	return &Machine{
		Strips: [][]Symbol{
			{Cherry, Seven, Lemon},
			{Cherry, Seven, Lemon},
			{Cherry, Seven, Bell},
		},
		Paytable: []Pay{
			{Seven, 3, 100},
			{Cherry, 1, 2},
			{Cherry, 2, 5},
			{Cherry, 3, 20},
		},
		Bets: []int64{1, 10},
	}
}

func TestEvaluate(t *testing.T) {
	m := tiny()
	tests := []struct {
		name  string
		stops []int
		want  int64
	}{
		{"three sevens", []int{1, 1, 1}, 100},
		{"three cherries pay as three, not one", []int{0, 0, 0}, 20},
		{"two cherries", []int{0, 0, 1}, 5},
		{"one cherry", []int{0, 1, 0}, 2},
		{"cherries not from the first reel", []int{1, 0, 0}, 0},
		{"two sevens pay nothing", []int{1, 1, 2}, 0},
		{"no match", []int{2, 1, 2}, 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := m.Evaluate(tt.stops)
			if got.Multiplier != tt.want {
				t.Errorf("Evaluate(%v) = %d (%v), want %d", tt.stops, got.Multiplier, got.Symbols, tt.want)
			}
			if !slices.Equal(got.Stops, tt.stops) {
				t.Errorf("Stops = %v, want %v", got.Stops, tt.stops)
			}
		})
	}
}

func TestEvaluateSymbols(t *testing.T) {
	got := tiny().Evaluate([]int{2, 1, 2})
	want := []Symbol{Lemon, Seven, Bell}
	if !slices.Equal(got.Symbols, want) {
		t.Errorf("Symbols = %v, want %v", got.Symbols, want)
	}
}

// fixedRNG возвращает заранее заданные позиции по очереди.
type fixedRNG struct{ vals []int }

func (r *fixedRNG) IntN(int) int {
	v := r.vals[0]
	r.vals = r.vals[1:]
	return v
}

func TestSpinUsesRNG(t *testing.T) {
	got := tiny().Spin(&fixedRNG{vals: []int{1, 1, 1}})
	if !slices.Equal(got.Stops, []int{1, 1, 1}) || got.Multiplier != 100 {
		t.Errorf("Spin = %+v, want stops [1 1 1] and multiplier 100", got)
	}
}

func TestValidBet(t *testing.T) {
	m := tiny()
	for bet, want := range map[int64]bool{1: true, 10: true, 0: false, 5: false, -1: false} {
		if got := m.ValidBet(bet); got != want {
			t.Errorf("ValidBet(%d) = %v, want %v", bet, got, want)
		}
	}
}

func TestValidate(t *testing.T) {
	if err := tiny().Validate(); err != nil {
		t.Errorf("tiny: %v", err)
	}
	bad := tiny()
	bad.Paytable = append(bad.Paytable, Pay{Bar, 3, 50}, Pay{Seven, 4, 10})
	bad.Bets = []int64{0}
	if err := bad.Validate(); err == nil {
		t.Error("want error for symbol not on strips, count > reels and zero bet")
	}
}

func TestClassicStrips(t *testing.T) {
	m := Classic()
	if err := m.Validate(); err != nil {
		t.Fatal(err)
	}
	for i, strip := range m.Strips {
		for j := range strip {
			next := strip[(j+1)%len(strip)]
			if strip[j] == next {
				t.Errorf("strip %d: %q repeats at positions %d and %d", i, next, j, (j+1)%len(strip))
			}
		}
	}
}

func TestCryptoRNGUniform(t *testing.T) {
	const n, draws = 5, 50_000
	var counts [n]int
	for range draws {
		v := CryptoRNG{}.IntN(n)
		if v < 0 || v >= n {
			t.Fatalf("IntN(%d) = %d, out of range", n, v)
		}
		counts[v]++
	}
	// Ожидание 10 000 на значение, σ ≈ 89: допуск 500 — больше 5σ,
	// тест не мигает, но грубый перекос поймает.
	for v, c := range counts {
		if c < draws/n-500 || c > draws/n+500 {
			t.Errorf("value %d drawn %d times, want about %d", v, c, draws/n)
		}
	}
}
