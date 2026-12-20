package config

import (
	"slices"
	"strings"
	"testing"
)

func env(m map[string]string) func(string) string {
	return func(k string) string { return m[k] }
}

func TestDefaults(t *testing.T) {
	cfg, err := load(env(map[string]string{"APP_TOKEN": "dev"}))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Addr != ":8080" || cfg.DBPath != "slot.db" || cfg.InitialBalance != 1000 || cfg.CORSOrigins != nil {
		t.Errorf("defaults = %+v", cfg)
	}
}

func TestCORSOrigins(t *testing.T) {
	cfg, err := load(env(map[string]string{
		"APP_TOKEN":    "dev",
		"CORS_ORIGINS": " http://localhost:5000, ,https://slot.example ",
	}))
	if err != nil {
		t.Fatal(err)
	}
	if want := []string{"http://localhost:5000", "https://slot.example"}; !slices.Equal(cfg.CORSOrigins, want) {
		t.Errorf("CORSOrigins = %q, want %q", cfg.CORSOrigins, want)
	}
}

func TestAllErrorsAtOnce(t *testing.T) {
	_, err := load(env(map[string]string{"INITIAL_BALANCE": "-5"}))
	if err == nil {
		t.Fatal("want error")
	}
	for _, want := range []string{"APP_TOKEN", "INITIAL_BALANCE"} {
		if !strings.Contains(err.Error(), want) {
			t.Errorf("error %q does not mention %s", err, want)
		}
	}
}
