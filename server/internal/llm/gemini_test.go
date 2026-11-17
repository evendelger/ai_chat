package llm

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// fakeGemini поднимает httptest-сервер, который проверяет запрос
// и отвечает через handler.
func fakeGemini(t *testing.T, handler func(w http.ResponseWriter, req geminiRequest)) *Gemini {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			t.Errorf("method = %s, want POST", r.Method)
		}
		if want := "/models/test-model:streamGenerateContent"; r.URL.Path != want {
			t.Errorf("path = %s, want %s", r.URL.Path, want)
		}
		if r.URL.Query().Get("alt") != "sse" {
			t.Errorf("alt = %q, want sse", r.URL.Query().Get("alt"))
		}
		if r.URL.Query().Has("key") {
			t.Error("api key must not be in URL")
		}
		if got := r.Header.Get("x-goog-api-key"); got != "secret" {
			t.Errorf("x-goog-api-key = %q", got)
		}
		var req geminiRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			t.Errorf("decode request: %v", err)
		}
		handler(w, req)
	}))
	t.Cleanup(srv.Close)

	g := NewGemini("secret", "test-model")
	g.BaseURL = srv.URL
	return g
}

func sse(w http.ResponseWriter, events ...string) {
	w.Header().Set("Content-Type", "text/event-stream")
	for _, e := range events {
		_, _ = io.WriteString(w, "data: "+e+"\r\n\r\n")
		w.(http.Flusher).Flush()
	}
}

func textChunk(text, finish string) string {
	b, _ := json.Marshal(map[string]any{
		"candidates": []any{map[string]any{
			"content":      map[string]any{"role": "model", "parts": []any{map[string]any{"text": text}}},
			"finishReason": finish,
		}},
	})
	return string(b)
}

func collect(t *testing.T, g *Gemini, history []Message) (string, error) {
	t.Helper()
	var b strings.Builder
	err := g.Stream(context.Background(), history, func(d string) { b.WriteString(d) })
	return b.String(), err
}

var oneQuestion = []Message{{Role: RoleUser, Text: "привет"}}

func TestGeminiStreams(t *testing.T) {
	g := fakeGemini(t, func(w http.ResponseWriter, req geminiRequest) {
		if req.SystemInstruction == nil || req.SystemInstruction.Parts[0].Text != DefaultSystemPrompt {
			t.Errorf("systemInstruction = %+v", req.SystemInstruction)
		}
		sse(w,
			textChunk("Здрав", ""),
			`{"candidates":[{"content":{"role":"model","parts":[{"text":"думаю…","thought":true},{"text":"ствуйте"}]}}]}`,
			textChunk("!", "STOP"),
			`{"usageMetadata":{"totalTokenCount":5}}`,
		)
	})

	got, err := collect(t, g, oneQuestion)
	if err != nil {
		t.Fatalf("Stream: %v", err)
	}
	if got != "Здравствуйте!" {
		t.Errorf("text = %q", got)
	}
}

func TestGeminiHistoryMapping(t *testing.T) {
	history := []Message{
		{Role: RoleAssistant, Text: "обрезанный ответ"}, // ведущий ответ отбрасывается
		{Role: RoleUser, Text: "q1"},
		{Role: RoleAssistant, Text: "a1"},
		{Role: RoleUser, Text: "q2"}, // ответ на q2 отменён до первого токена
		{Role: RoleUser, Text: "q3"},
	}
	g := fakeGemini(t, func(w http.ResponseWriter, req geminiRequest) {
		want := []geminiContent{
			{Role: "user", Parts: []geminiPart{{Text: "q1"}}},
			{Role: "model", Parts: []geminiPart{{Text: "a1"}}},
			{Role: "user", Parts: []geminiPart{{Text: "q2"}, {Text: "q3"}}},
		}
		gotJSON, _ := json.Marshal(req.Contents)
		wantJSON, _ := json.Marshal(want)
		if string(gotJSON) != string(wantJSON) {
			t.Errorf("contents = %s\nwant %s", gotJSON, wantJSON)
		}
		sse(w, textChunk("ok", "STOP"))
	})
	if _, err := collect(t, g, history); err != nil {
		t.Fatal(err)
	}
}

func TestGeminiNoSystemPrompt(t *testing.T) {
	g := fakeGemini(t, func(w http.ResponseWriter, req geminiRequest) {
		if req.SystemInstruction != nil {
			t.Errorf("systemInstruction = %+v, want nil", req.SystemInstruction)
		}
		sse(w, textChunk("ok", "STOP"))
	})
	g.SystemPrompt = ""
	if _, err := collect(t, g, oneQuestion); err != nil {
		t.Fatal(err)
	}
}

func TestGeminiErrors(t *testing.T) {
	tests := []struct {
		name        string
		handler     func(w http.ResponseWriter)
		wantText    string
		rateLimited bool
		wantInErr   string
	}{
		{
			name: "429 json",
			handler: func(w http.ResponseWriter) {
				w.WriteHeader(http.StatusTooManyRequests)
				_, _ = io.WriteString(w, `{"error":{"code":429,"message":"Quota exceeded","status":"RESOURCE_EXHAUSTED"}}`)
			},
			rateLimited: true,
			wantInErr:   "Quota exceeded",
		},
		{
			name: "429 plain",
			handler: func(w http.ResponseWriter) {
				w.WriteHeader(http.StatusTooManyRequests)
				_, _ = io.WriteString(w, "slow down")
			},
			rateLimited: true,
			wantInErr:   "slow down",
		},
		{
			name: "400 with body",
			handler: func(w http.ResponseWriter) {
				w.WriteHeader(http.StatusBadRequest)
				_, _ = io.WriteString(w, `{"error":{"code":400,"message":"API key not valid","status":"INVALID_ARGUMENT"}}`)
			},
			wantInErr: "API key not valid",
		},
		{
			name:      "safety after tokens",
			handler:   func(w http.ResponseWriter) { sse(w, textChunk("начало ", ""), textChunk("", "SAFETY")) },
			wantText:  "начало ",
			wantInErr: "SAFETY",
		},
		{
			name: "prompt blocked",
			handler: func(w http.ResponseWriter) {
				sse(w, `{"promptFeedback":{"blockReason":"PROHIBITED_CONTENT"}}`)
			},
			wantInErr: "PROHIBITED_CONTENT",
		},
		{
			name: "error event mid-stream",
			handler: func(w http.ResponseWriter) {
				sse(w, textChunk("a", ""), `{"error":{"code":429,"message":"quota","status":"RESOURCE_EXHAUSTED"}}`)
			},
			wantText:    "a",
			rateLimited: true,
		},
		{
			name:      "stream cut without finishReason",
			handler:   func(w http.ResponseWriter) { sse(w, textChunk("обрыв", "")) },
			wantText:  "обрыв",
			wantInErr: "without finishReason",
		},
		{
			name:      "broken json",
			handler:   func(w http.ResponseWriter) { sse(w, "{not json") },
			wantInErr: "decode chunk",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			g := fakeGemini(t, func(w http.ResponseWriter, _ geminiRequest) { tt.handler(w) })
			got, err := collect(t, g, oneQuestion)
			if err == nil {
				t.Fatal("want error")
			}
			if got != tt.wantText {
				t.Errorf("text = %q, want %q", got, tt.wantText)
			}
			if errors.Is(err, ErrRateLimited) != tt.rateLimited {
				t.Errorf("errors.Is(ErrRateLimited) = %v, err = %v", !tt.rateLimited, err)
			}
			if !strings.Contains(err.Error(), tt.wantInErr) {
				t.Errorf("err = %v, want to contain %q", err, tt.wantInErr)
			}
			if strings.Contains(err.Error(), "secret") {
				t.Errorf("api key leaked into error: %v", err)
			}
		})
	}
}

func TestGeminiMaxTokensIsComplete(t *testing.T) {
	g := fakeGemini(t, func(w http.ResponseWriter, _ geminiRequest) {
		sse(w, textChunk("длинный ответ", "MAX_TOKENS"))
	})
	got, err := collect(t, g, oneQuestion)
	if err != nil || got != "длинный ответ" {
		t.Fatalf("got %q, %v", got, err)
	}
}

// Отмена посреди стрима: Stream возвращает context.Canceled быстро,
// даже если сервер продолжает держать соединение.
func TestGeminiCancelMidStream(t *testing.T) {
	release := make(chan struct{})
	g := fakeGemini(t, func(w http.ResponseWriter, _ geminiRequest) {
		sse(w, textChunk("первый ", ""))
		<-release // держим соединение открытым
	})
	defer close(release)

	ctx, cancel := context.WithCancel(context.Background())
	var got strings.Builder
	errCh := make(chan error, 1)
	go func() {
		errCh <- g.Stream(ctx, oneQuestion, func(d string) {
			got.WriteString(d)
			cancel() // отменяем после первого куска
		})
	}()

	select {
	case err := <-errCh:
		if !errors.Is(err, context.Canceled) {
			t.Fatalf("err = %v, want context.Canceled", err)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("Stream did not return after cancel")
	}
	if got.String() != "первый " {
		t.Errorf("text = %q", got.String())
	}
}

func TestGeminiCancelBeforeStart(t *testing.T) {
	g := fakeGemini(t, func(w http.ResponseWriter, _ geminiRequest) { sse(w, textChunk("x", "STOP")) })
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	err := g.Stream(ctx, oneQuestion, func(string) { t.Error("onDelta called") })
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("err = %v, want context.Canceled", err)
	}
}

func TestReadSSE(t *testing.T) {
	in := ": комментарий\n" +
		"event: message\n" +
		"data: {\"a\":1}\n\n" +
		"data:без пробела\r\n\r\n" +
		"data: строка1\n" +
		"data: строка2\n\n" +
		"data: " + strings.Repeat("x", 200<<10) + "\n\n" + // длиннее 64 KB
		"data: последнее без пустой строки"

	var got []string
	err := readSSE(strings.NewReader(in), func(d []byte) error {
		got = append(got, string(d))
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	want := []string{`{"a":1}`, "без пробела", "строка1\nстрока2", strings.Repeat("x", 200<<10), "последнее без пустой строки"}
	if len(got) != len(want) {
		t.Fatalf("got %d events, want %d", len(got), len(want))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("event %d = %.40q, want %.40q", i, got[i], want[i])
		}
	}
}
