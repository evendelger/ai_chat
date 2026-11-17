package llm

import (
	"context"
	"math/rand/v2"
	"strconv"
	"strings"
	"time"
)

// Mock отдаёт заготовленный markdown-ответ по словам с задержкой.
// Нужен для отладки UI без трат лимитов Gemini.
type Mock struct {
	MinDelay, MaxDelay time.Duration // пауза перед каждым куском
}

// NewMock возвращает Mock с задержкой 30–80 мс, похожей на настоящую модель.
func NewMock() *Mock {
	return &Mock{MinDelay: 30 * time.Millisecond, MaxDelay: 80 * time.Millisecond}
}

func (m *Mock) Name() string { return "mock" }

func (m *Mock) Stream(ctx context.Context, history []Message, onDelta func(string)) error {
	for _, chunk := range splitWords(mockReply(history)) {
		if err := m.sleep(ctx); err != nil {
			return err
		}
		onDelta(chunk)
	}
	return nil
}

// sleep ждёт случайную паузу или отмену ctx — что наступит раньше.
func (m *Mock) sleep(ctx context.Context) error {
	d := m.MinDelay
	if m.MaxDelay > m.MinDelay {
		d += rand.N(m.MaxDelay - m.MinDelay)
	}
	if d <= 0 {
		return ctx.Err()
	}
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-t.C:
		return nil
	}
}

// splitWords режет текст на куски «слово + пробелы за ним».
// Склейка кусков даёт исходный текст байт в байт, переводы строк сохраняются.
func splitWords(s string) []string {
	var chunks []string
	start := 0
	for i, r := range s {
		if r == ' ' || r == '\n' {
			continue
		}
		// Начало нового слова: всё, что было до него, — один кусок.
		if i > start && (s[i-1] == ' ' || s[i-1] == '\n') {
			chunks = append(chunks, s[start:i])
			start = i
		}
	}
	if start < len(s) {
		chunks = append(chunks, s[start:])
	}
	return chunks
}

// mockReply цитирует последний вопрос пользователя, чтобы в UI было видно,
// что ответ относится к нужному сообщению.
func mockReply(history []Message) string {
	question := ""
	for i := len(history) - 1; i >= 0; i-- {
		if history[i].Role == RoleUser {
			question = history[i].Text
			break
		}
	}

	var b strings.Builder
	b.WriteString("## Ответ mock-провайдера\n\n")
	if question != "" {
		b.WriteString("> " + strings.ReplaceAll(question, "\n", "\n> ") + "\n\n")
	}
	b.WriteString(`Это **заготовленный** ответ для отладки интерфейса. В истории сообщений: ` +
		strconv.Itoa(len(history)) + `.

Что стоит проверить:
- стриминг по словам и *курсивное* выделение;
- длинный ответ, который уходит ниже экрана;
- кнопку «Стоп» посреди генерации.

` + "```go" + `
func main() {
	fmt.Println("Привет из mock!")
}
` + "```" + `

Готово.`)
	return b.String()
}
