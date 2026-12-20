package slot

import "math"

// Stats — точные характеристики слота, посчитанные перебором всех комбинаций.
type Stats struct {
	Combinations int64
	RTP          float64   // средний возврат на 1 кредит ставки
	HitFrequency float64   // доля спинов с выигрышем
	StdDev       float64   // стандартное отклонение выигрыша на 1 кредит ставки
	ByPay        []float64 // вклад каждой строки Paytable в RTP, в том же порядке
}

// Stats перебирает все комбинации позиций остановки. Каждая равновероятна,
// поэтому RTP — среднее множителей по всем комбинациям. У Classic их 13 800,
// перебор занимает миллисекунды и даёт точное значение, без погрешности симуляции.
func (m *Machine) Stats() Stats {
	st := Stats{ByPay: make([]float64, len(m.Paytable))}
	var sum, sumSq, hits int64
	byPay := make([]int64, len(m.Paytable))

	stops := make([]int, len(m.Strips))
	for {
		out, pay := m.evaluate(stops)
		st.Combinations++
		sum += out.Multiplier
		sumSq += out.Multiplier * out.Multiplier
		if pay >= 0 {
			hits++
			byPay[pay] += out.Multiplier
		}

		// Следующая комбинация — как одометр: крутим последний барабан,
		// при переполнении сбрасываем его и переходим к предыдущему.
		i := len(stops) - 1
		for ; i >= 0; i-- {
			stops[i]++
			if stops[i] < len(m.Strips[i]) {
				break
			}
			stops[i] = 0
		}
		if i < 0 {
			break
		}
	}

	n := float64(st.Combinations)
	st.RTP = float64(sum) / n
	st.HitFrequency = float64(hits) / n
	st.StdDev = math.Sqrt(float64(sumSq)/n - st.RTP*st.RTP)
	for i, v := range byPay {
		st.ByPay[i] = float64(v) / n
	}
	return st
}
