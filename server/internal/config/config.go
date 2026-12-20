// Package config читает настройки сервера из переменных окружения.
package config

import (
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"
)

// Config — настройки сервера.
type Config struct {
	Addr           string   // адрес HTTP-сервера, например ":8080"
	AppToken       string   // общий Bearer-токен клиента
	DBPath         string   // путь к файлу SQLite
	InitialBalance int64    // баланс нового кошелька и после сброса
	CORSOrigins    []string // origins Flutter Web; "*" — любой
}

// Load читает конфиг из окружения процесса.
func Load() (Config, error) {
	return load(os.Getenv)
}

// load отделён от Load, чтобы тесты подставляли своё окружение.
func load(getenv func(string) string) (Config, error) {
	get := func(key, def string) string {
		if v := strings.TrimSpace(getenv(key)); v != "" {
			return v
		}
		return def
	}

	var errs []error
	cfg := Config{
		Addr:     get("ADDR", ":8080"),
		AppToken: get("APP_TOKEN", ""),
		DBPath:   get("DB_PATH", "slot.db"),
	}
	if cfg.AppToken == "" {
		errs = append(errs, errors.New("APP_TOKEN is required"))
	}

	balance, err := strconv.ParseInt(get("INITIAL_BALANCE", "1000"), 10, 64)
	if err != nil || balance <= 0 {
		errs = append(errs, fmt.Errorf("INITIAL_BALANCE must be a positive integer, got %q", getenv("INITIAL_BALANCE")))
	}
	cfg.InitialBalance = balance

	for o := range strings.SplitSeq(get("CORS_ORIGINS", ""), ",") {
		if o = strings.TrimSpace(o); o != "" {
			cfg.CORSOrigins = append(cfg.CORSOrigins, o)
		}
	}

	return cfg, errors.Join(errs...)
}
