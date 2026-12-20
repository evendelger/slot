// Package slot — математика слота: ленты барабанов, таблица выплат,
// выбор позиций остановки и расчёт выигрыша. Про HTTP и БД не знает:
// поэтому RTP считается тестом без сервера.
package slot

import (
	"errors"
	"fmt"
	"slices"
)

// Symbol — символ на ленте барабана.
type Symbol string

// Pay — строка таблицы выплат: Count одинаковых символов Symbol подряд
// на линии, начиная с первого барабана, платят Multiplier ставок.
type Pay struct {
	Symbol     Symbol `json:"symbol"`
	Count      int    `json:"count"`
	Multiplier int64  `json:"multiplier"`
}

// Machine — описание слота. Линия выплат одна: символы под позициями остановки.
type Machine struct {
	Strips   [][]Symbol // ленты барабанов слева направо
	Paytable []Pay
	Bets     []int64 // разрешённые ставки
}

// Outcome — результат спина.
type Outcome struct {
	Stops      []int    // позиция остановки на каждой ленте
	Symbols    []Symbol // символы на линии выплат
	Multiplier int64    // выигрыш = ставка × Multiplier; 0 — проигрыш
}

// Spin выбирает позицию остановки каждого барабана и считает выигрыш.
func (m *Machine) Spin(rng RNG) Outcome {
	stops := make([]int, len(m.Strips))
	for i, strip := range m.Strips {
		stops[i] = rng.IntN(len(strip))
	}
	out, _ := m.evaluate(stops)
	return out
}

// Evaluate считает результат для заданных позиций остановки.
// Позиции должны быть в пределах лент: их выбирает Spin, а не клиент.
func (m *Machine) Evaluate(stops []int) Outcome {
	out, _ := m.evaluate(stops)
	return out
}

// evaluate дополнительно возвращает индекс сработавшей строки Paytable
// (-1 — проигрыш): по нему Stats раскладывает RTP по строкам таблицы.
func (m *Machine) evaluate(stops []int) (Outcome, int) {
	symbols := make([]Symbol, len(stops))
	for i, stop := range stops {
		symbols[i] = m.Strips[i][stop]
	}

	// Сколько одинаковых символов подряд с первого барабана.
	run := 1
	for run < len(symbols) && symbols[run] == symbols[0] {
		run++
	}

	// Платит самая дорогая строка, которую покрывает серия:
	// три вишни платят как три, а не как одна.
	best := -1
	for i, p := range m.Paytable {
		if p.Symbol == symbols[0] && p.Count <= run &&
			(best < 0 || p.Multiplier > m.Paytable[best].Multiplier) {
			best = i
		}
	}

	out := Outcome{Stops: slices.Clone(stops), Symbols: symbols}
	if best >= 0 {
		out.Multiplier = m.Paytable[best].Multiplier
	}
	return out, best
}

// ValidBet сообщает, разрешена ли ставка.
func (m *Machine) ValidBet(bet int64) bool {
	return slices.Contains(m.Bets, bet)
}

// Validate проверяет, что описание слота согласовано: сервер не стартует
// с лентой без символов или выплатой за символ, которого нет на лентах.
func (m *Machine) Validate() error {
	var errs []error
	if len(m.Strips) == 0 {
		errs = append(errs, errors.New("no strips"))
	}
	onStrips := map[Symbol]bool{}
	for i, strip := range m.Strips {
		if len(strip) == 0 {
			errs = append(errs, fmt.Errorf("strip %d is empty", i))
		}
		for _, s := range strip {
			onStrips[s] = true
		}
	}
	for _, p := range m.Paytable {
		if !onStrips[p.Symbol] {
			errs = append(errs, fmt.Errorf("pay for %q: symbol is not on strips", p.Symbol))
		}
		if p.Count < 1 || p.Count > len(m.Strips) {
			errs = append(errs, fmt.Errorf("pay for %q: count %d out of 1..%d", p.Symbol, p.Count, len(m.Strips)))
		}
		if p.Multiplier <= 0 {
			errs = append(errs, fmt.Errorf("pay for %q: multiplier must be positive", p.Symbol))
		}
	}
	if len(m.Bets) == 0 {
		errs = append(errs, errors.New("no bets"))
	}
	for _, b := range m.Bets {
		if b <= 0 {
			errs = append(errs, fmt.Errorf("bet %d must be positive", b))
		}
	}
	return errors.Join(errs...)
}
