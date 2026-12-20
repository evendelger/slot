// Package store хранит кошельки и спины в SQLite.
package store

import (
	"context"
	"database/sql"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	_ "modernc.org/sqlite"
)

//go:embed schema.sql
var schema string

var (
	// ErrInsufficientFunds — на балансе меньше ставки.
	ErrInsufficientFunds = errors.New("insufficient funds")
	// ErrIDConflict — спин с таким id уже был, но с другой ставкой.
	ErrIDConflict = errors.New("spin id reused with a different bet")
)

// NewSpin — спин, уже сыгранный слотом: остаётся провести его по кошельку.
type NewSpin struct {
	ID      string
	Bet     int64
	Stops   []int
	Symbols []string
	Win     int64
}

// Spin — проведённый спин.
type Spin struct {
	ID        string
	Bet       int64
	Stops     []int
	Symbols   []string
	Win       int64
	Balance   int64 // баланс после спина
	CreatedAt time.Time
}

// Store — хранилище поверх database/sql.
type Store struct {
	db             *sql.DB
	initialBalance int64            // баланс нового кошелька и после сброса
	now            func() time.Time // подменяется в тестах
}

// Open открывает (или создаёт) базу по пути path и применяет схему.
// path == ":memory:" — база в памяти, для тестов.
func Open(ctx context.Context, path string, initialBalance int64) (*Store, error) {
	// _txlock=immediate берёт блокировку записи в начале транзакции.
	// Спины одного клиента из параллельных запросов проводятся строго
	// по очереди: второй увидит баланс и спины, записанные первым.
	dsn := path + "?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_txlock=immediate"
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	if path == ":memory:" {
		// Каждое соединение с :memory: — своя пустая база. Одно соединение — одна база.
		db.SetMaxOpenConns(1)
	}
	if _, err := db.ExecContext(ctx, schema); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("apply schema: %w", err)
	}
	return &Store{db: db, initialBalance: initialBalance, now: time.Now}, nil
}

// Close закрывает базу.
func (s *Store) Close() error { return s.db.Close() }

// Balance возвращает баланс клиента. Кошелёк создаётся при первом
// обращении с начальным балансом.
func (s *Store) Balance(ctx context.Context, clientID string) (int64, error) {
	var balance int64
	err := s.inTx(ctx, func(tx *sql.Tx) error {
		if err := s.ensureWallet(ctx, tx, clientID); err != nil {
			return err
		}
		return tx.QueryRowContext(ctx,
			`SELECT balance FROM wallets WHERE client_id = ?`, clientID).Scan(&balance)
	})
	return balance, err
}

// ResetBalance возвращает баланс к начальному. Только для демо: в настоящем
// слоте деньги приходят из кошелька оператора, а не по кнопке.
func (s *Store) ResetBalance(ctx context.Context, clientID string) (int64, error) {
	_, err := s.db.ExecContext(ctx, `
		INSERT INTO wallets (client_id, balance, updated_at) VALUES (?, ?, ?)
		ON CONFLICT (client_id) DO UPDATE SET balance = excluded.balance, updated_at = excluded.updated_at`,
		clientID, s.initialBalance, s.now().UnixMilli())
	if err != nil {
		return 0, fmt.Errorf("reset balance: %w", err)
	}
	return s.initialBalance, nil
}

// PlaceSpin проводит спин: списывает ставку, начисляет выигрыш и сохраняет
// результат в одной транзакции. Либо всё, либо ничего: ставка не спишется
// без записи спина, и выигрыш не начислится дважды.
//
// Идемпотентность: если у клиента уже есть спин с этим id, кошелёк не трогается
// и возвращается сохранённый результат (replayed = true). Так клиент, не
// получивший ответ из-за сети, повторяет запрос и видит ту же крутку.
// Тот же id с другой ставкой — ErrIDConflict: это уже другой запрос.
func (s *Store) PlaceSpin(ctx context.Context, clientID string, in NewSpin) (sp Spin, replayed bool, err error) {
	err = s.inTx(ctx, func(tx *sql.Tx) error {
		prev, err := getSpin(ctx, tx, clientID, in.ID)
		switch {
		case err == nil:
			if prev.Bet != in.Bet {
				return ErrIDConflict
			}
			sp, replayed = prev, true
			return nil
		case !errors.Is(err, sql.ErrNoRows):
			return fmt.Errorf("get spin: %w", err)
		}

		if err := s.ensureWallet(ctx, tx, clientID); err != nil {
			return err
		}
		now := s.now().UnixMilli()

		// Проверка баланса и списание — одним UPDATE: между ними
		// не вклинится другой спин того же клиента.
		var balance int64
		err = tx.QueryRowContext(ctx, `
			UPDATE wallets SET balance = balance - ? + ?, updated_at = ?
			WHERE client_id = ? AND balance >= ?
			RETURNING balance`,
			in.Bet, in.Win, now, clientID, in.Bet).Scan(&balance)
		if errors.Is(err, sql.ErrNoRows) {
			return ErrInsufficientFunds
		}
		if err != nil {
			return fmt.Errorf("update wallet: %w", err)
		}

		stops, _ := json.Marshal(in.Stops) // []int и []string маршалятся без ошибок
		symbols, _ := json.Marshal(in.Symbols)
		if _, err := tx.ExecContext(ctx, `
			INSERT INTO spins (client_id, id, bet, stops, symbols, win, balance, created_at)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
			clientID, in.ID, in.Bet, stops, symbols, in.Win, balance, now); err != nil {
			return fmt.Errorf("insert spin: %w", err)
		}

		sp = Spin{
			ID: in.ID, Bet: in.Bet, Stops: in.Stops, Symbols: in.Symbols,
			Win: in.Win, Balance: balance, CreatedAt: time.UnixMilli(now),
		}
		return nil
	})
	if err != nil {
		return Spin{}, false, err
	}
	return sp, replayed, nil
}

func (s *Store) ensureWallet(ctx context.Context, tx *sql.Tx, clientID string) error {
	_, err := tx.ExecContext(ctx, `
		INSERT INTO wallets (client_id, balance, updated_at) VALUES (?, ?, ?)
		ON CONFLICT (client_id) DO NOTHING`,
		clientID, s.initialBalance, s.now().UnixMilli())
	if err != nil {
		return fmt.Errorf("ensure wallet: %w", err)
	}
	return nil
}

func getSpin(ctx context.Context, tx *sql.Tx, clientID, id string) (Spin, error) {
	var sp Spin
	var stops, symbols string
	var created int64
	err := tx.QueryRowContext(ctx, `
		SELECT id, bet, stops, symbols, win, balance, created_at
		FROM spins WHERE client_id = ? AND id = ?`, clientID, id).
		Scan(&sp.ID, &sp.Bet, &stops, &symbols, &sp.Win, &sp.Balance, &created)
	if err != nil {
		return Spin{}, err
	}
	if err := json.Unmarshal([]byte(stops), &sp.Stops); err != nil {
		return Spin{}, fmt.Errorf("decode stops: %w", err)
	}
	if err := json.Unmarshal([]byte(symbols), &sp.Symbols); err != nil {
		return Spin{}, fmt.Errorf("decode symbols: %w", err)
	}
	sp.CreatedAt = time.UnixMilli(created)
	return sp, nil
}

func (s *Store) inTx(ctx context.Context, fn func(*sql.Tx) error) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	if err := fn(tx); err != nil {
		_ = tx.Rollback()
		return err
	}
	return tx.Commit()
}
