package llm

import (
	"context"
	"errors"
	"slices"
	"strings"
	"testing"
	"time"
)

func TestSplitWords(t *testing.T) {
	tests := []struct {
		in   string
		want []string
	}{
		{"", nil},
		{"один", []string{"один"}},
		{"Привет, мир!", []string{"Привет, ", "мир!"}},
		{"  отступ", []string{"  ", "отступ"}},
		{"a\n\n- b  c \n", []string{"a\n\n", "- ", "b  ", "c \n"}},
	}
	for _, tt := range tests {
		got := splitWords(tt.in)
		if !slices.Equal(got, tt.want) {
			t.Errorf("splitWords(%q) = %q, want %q", tt.in, got, tt.want)
		}
		if j := strings.Join(got, ""); j != tt.in {
			t.Errorf("join(splitWords(%q)) = %q", tt.in, j)
		}
	}
}

func TestMockStreamsWholeReply(t *testing.T) {
	m := &Mock{} // без задержек
	history := []Message{
		{Role: RoleUser, Text: "первый"},
		{Role: RoleAssistant, Text: "ответ"},
		{Role: RoleUser, Text: "второй вопрос"},
	}

	var b strings.Builder
	n := 0
	err := m.Stream(context.Background(), history, func(d string) {
		b.WriteString(d)
		n++
	})
	if err != nil {
		t.Fatalf("Stream: %v", err)
	}
	if got, want := b.String(), mockReply(history); got != want {
		t.Fatalf("reply mismatch:\n got %q\nwant %q", got, want)
	}
	if n < 10 {
		t.Errorf("got %d deltas, want reply split into words", n)
	}
	if !strings.Contains(b.String(), "> второй вопрос") {
		t.Errorf("reply does not quote the last user message:\n%s", b.String())
	}
	if !strings.Contains(b.String(), "```go") {
		t.Errorf("reply has no code block")
	}
}

func TestMockStopsOnCancel(t *testing.T) {
	m := &Mock{MinDelay: time.Millisecond, MaxDelay: 2 * time.Millisecond}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	n := 0
	err := m.Stream(ctx, []Message{{Role: RoleUser, Text: "hi"}}, func(string) {
		n++
		if n == 3 {
			cancel()
		}
	})
	if !errors.Is(err, context.Canceled) {
		t.Fatalf("err = %v, want context.Canceled", err)
	}
	if n != 3 {
		t.Errorf("got %d deltas after cancel, want 3", n)
	}
}

func TestMockCancelledBeforeStart(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	called := false
	err := (&Mock{}).Stream(ctx, nil, func(string) { called = true })
	if !errors.Is(err, context.Canceled) || called {
		t.Fatalf("err = %v, called = %v; want context.Canceled and no deltas", err, called)
	}
}

// Mock должен удовлетворять интерфейсу Provider.
var _ Provider = (*Mock)(nil)
