package config

import (
	"strings"
	"testing"
)

func env(m map[string]string) func(string) string {
	return func(k string) string { return m[k] }
}

func TestLoadDefaults(t *testing.T) {
	cfg, err := load(env(map[string]string{"APP_TOKEN": "dev"}))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if cfg.Addr != ":8080" || cfg.Provider != ProviderMock || cfg.DBPath != "ai_chat.db" {
		t.Errorf("unexpected defaults: %+v", cfg)
	}
}

func TestLoadErrors(t *testing.T) {
	tests := []struct {
		name string
		env  map[string]string
		want []string
	}{
		{"no token", map[string]string{}, []string{"APP_TOKEN"}},
		{"gemini without key and model", map[string]string{"APP_TOKEN": "x", "PROVIDER": "gemini"}, []string{"GEMINI_API_KEY", "GEMINI_MODEL"}},
		{"unknown provider", map[string]string{"APP_TOKEN": "x", "PROVIDER": "ollama"}, []string{`"ollama"`}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := load(env(tt.env))
			if err == nil {
				t.Fatal("expected error")
			}
			for _, w := range tt.want {
				if !strings.Contains(err.Error(), w) {
					t.Errorf("error %q does not mention %q", err, w)
				}
			}
		})
	}
}

func TestLoadGemini(t *testing.T) {
	cfg, err := load(env(map[string]string{
		"APP_TOKEN": "x", "PROVIDER": "Gemini", "GEMINI_API_KEY": "k", "GEMINI_MODEL": "m",
	}))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if cfg.Provider != ProviderGemini {
		t.Errorf("provider = %q", cfg.Provider)
	}
}
