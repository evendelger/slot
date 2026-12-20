package slot

import (
	"math"
	"math/rand/v2"
	"testing"
)

// Целевой RTP и допуск. Таблицу выплат подгоняют, глядя на вывод
// make rtp: точное значение и вклад каждой строки.
const (
	targetRTP    = 0.96
	rtpTolerance = 0.005
)

func TestStats(t *testing.T) {
	m := Classic()
	st := m.Stats()

	t.Logf("combinations: %d", st.Combinations)
	t.Logf("RTP:          %.4f", st.RTP)
	t.Logf("hit freq:     %.4f (1 win in %.1f spins)", st.HitFrequency, 1/st.HitFrequency)
	t.Logf("std dev:      %.2f bets", st.StdDev)
	for i, p := range m.Paytable {
		t.Logf("  %d × %-6s ×%-4d → %.4f", p.Count, p.Symbol, p.Multiplier, st.ByPay[i])
	}

	if math.Abs(st.RTP-targetRTP) > rtpTolerance {
		t.Errorf("RTP = %.4f, want %.3f ± %.3f", st.RTP, targetRTP, rtpTolerance)
	}
	var sum float64
	for _, v := range st.ByPay {
		sum += v
	}
	if math.Abs(sum-st.RTP) > 1e-9 {
		t.Errorf("sum of ByPay = %.6f, want RTP %.6f", sum, st.RTP)
	}
}

// TestRTPSimulation крутит 1 000 000 спинов и сравнивает RTP с точным.
// Симуляция сходится медленно: погрешность — σ/√N, у Classic это ±0,55 %
// на миллион спинов. Поэтому таблицу подгоняют по Stats, а симуляция
// проверяет, что Spin и Stats считают одно и то же.
func TestRTPSimulation(t *testing.T) {
	if testing.Short() {
		t.Skip("1M spins; skipped with -short")
	}
	const spins = 1_000_000
	m := Classic()
	exact := m.Stats()
	rng := rand.New(rand.NewPCG(1, 2)) // фиксированный seed: тест воспроизводим

	var won, hits int64
	for range spins {
		out := m.Spin(rng)
		won += out.Multiplier
		if out.Multiplier > 0 {
			hits++
		}
	}
	rtp := float64(won) / spins
	se := exact.StdDev / math.Sqrt(spins)

	t.Logf("spins:    %d", spins)
	t.Logf("RTP:      %.4f (exact %.4f, diff %+.4f = %+.1fσ)", rtp, exact.RTP, rtp-exact.RTP, (rtp-exact.RTP)/se)
	t.Logf("hit freq: %.4f (exact %.4f)", float64(hits)/spins, exact.HitFrequency)
	t.Logf("σ/√N:     %.4f — погрешность симуляции", se)

	if math.Abs(rtp-exact.RTP) > 4*se {
		t.Errorf("simulated RTP %.4f is more than 4σ from exact %.4f", rtp, exact.RTP)
	}
}
