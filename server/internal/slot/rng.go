package slot

import (
	"crypto/rand"
	"math/big"
)

// RNG выбирает позицию остановки: равномерно от 0 до n-1.
// *math/rand/v2.Rand подходит как есть: его используют тесты и симуляция RTP,
// где нужна воспроизводимость по seed.
type RNG interface {
	IntN(n int) int
}

// CryptoRNG — RNG сервера на crypto/rand. Следующую позицию нельзя
// предсказать по предыдущим, в отличие от math/rand с известным seed.
type CryptoRNG struct{}

// IntN возвращает равномерное число от 0 до n-1.
func (CryptoRNG) IntN(n int) int {
	// rand.Int отбрасывает «лишние» значения и даёт ровное распределение.
	// Остаток от деления (random % n) дал бы перекос: при n, не делящем
	// 2^64 нацело, младшие позиции выпадали бы чуть чаще.
	v, err := rand.Int(rand.Reader, big.NewInt(int64(n)))
	if err != nil {
		// rand.Reader не возвращает ошибок (Go 1.24+): при сбое ОС процесс падает раньше.
		panic(err)
	}
	return int(v.Int64())
}
