// Package config читает настройки сервера из переменных окружения.
package config

import (
	"errors"
	"fmt"
	"os"
	"strings"
)

// Провайдеры LLM.
const (
	ProviderMock   = "mock"
	ProviderGemini = "gemini"
)

// Config — настройки сервера.
type Config struct {
	Addr         string // адрес HTTP-сервера, например ":8080"
	AppToken     string // общий Bearer-токен клиента
	DBPath       string // путь к файлу SQLite
	Provider     string // mock | gemini
	GeminiAPIKey string
	GeminiModel  string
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

	cfg := Config{
		Addr:         get("ADDR", ":8080"),
		AppToken:     get("APP_TOKEN", ""),
		DBPath:       get("DB_PATH", "ai_chat.db"),
		Provider:     strings.ToLower(get("PROVIDER", ProviderMock)),
		GeminiAPIKey: get("GEMINI_API_KEY", ""),
		GeminiModel:  get("GEMINI_MODEL", ""),
	}

	return cfg, cfg.validate()
}

func (c Config) validate() error {
	var errs []error
	if c.AppToken == "" {
		errs = append(errs, errors.New("APP_TOKEN is required"))
	}
	switch c.Provider {
	case ProviderMock:
	case ProviderGemini:
		if c.GeminiAPIKey == "" {
			errs = append(errs, errors.New("GEMINI_API_KEY is required for PROVIDER=gemini"))
		}
		if c.GeminiModel == "" {
			errs = append(errs, errors.New("GEMINI_MODEL is required for PROVIDER=gemini"))
		}
	default:
		errs = append(errs, fmt.Errorf("unknown PROVIDER %q (want %q or %q)", c.Provider, ProviderMock, ProviderGemini))
	}
	return errors.Join(errs...)
}
