package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/evendelger/slot/server/internal/config"
	"github.com/evendelger/slot/server/internal/httpapi"
	"github.com/evendelger/slot/server/internal/slot"
	"github.com/evendelger/slot/server/internal/store"
)

const shutdownTimeout = 10 * time.Second

func main() {
	slog.SetDefault(slog.New(slog.NewTextHandler(os.Stdout, nil)))
	if err := run(); err != nil {
		slog.Error("server stopped with error", "err", err)
		os.Exit(1)
	}
}

func run() error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}

	machine := slot.Classic()
	if err := machine.Validate(); err != nil {
		return fmt.Errorf("slot machine: %w", err)
	}
	stats := machine.Stats() // перебор 13 800 комбинаций — миллисекунды

	// ctx отменяется по Ctrl+C или SIGTERM (systemd stop).
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	st, err := store.Open(ctx, cfg.DBPath, cfg.InitialBalance)
	if err != nil {
		return err
	}
	defer st.Close()

	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("ok"))
	})
	httpapi.Register(mux, st, machine, slot.CryptoRNG{}, cfg.AppToken)

	srv := &http.Server{
		Addr:              cfg.Addr, // ":8080", а не "localhost:8080" — иначе телефон не достучится
		Handler:           httpapi.CORS(cfg.CORSOrigins, mux),
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      15 * time.Second, // все ответы короткие, стримов нет
		IdleTimeout:       120 * time.Second,
		// BaseContext с ctx, как в ai_chat, здесь не задан: там он закрывал
		// WebSocket-сессии, а здесь отменил бы спин, начатый до сигнала.
		// Запросы короткие, Shutdown дождётся, пока они допишутся в БД.
	}

	errCh := make(chan error, 1)
	go func() {
		slog.Info("server started",
			"addr", cfg.Addr, "db", cfg.DBPath, "cors", cfg.CORSOrigins,
			"rtp", fmt.Sprintf("%.4f", stats.RTP), "hit_freq", fmt.Sprintf("%.4f", stats.HitFrequency))
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	select {
	case err := <-errCh: // не смогли стартовать (например, порт занят)
		return err
	case <-ctx.Done():
	}

	slog.Info("shutting down")
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	// Shutdown ждёт запросы в работе: спин, начатый до сигнала, допишется в БД.
	// БД закроется в defer уже после этого.
	if err := srv.Shutdown(shutdownCtx); err != nil {
		return err
	}
	slog.Info("server stopped")
	return nil
}
