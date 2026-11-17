package llm

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"time"
)

const (
	// GeminiBaseURL — адрес Gemini API. В тестах подменяется на httptest-сервер.
	GeminiBaseURL = "https://generativelanguage.googleapis.com/v1beta"

	// DefaultSystemPrompt уходит в systemInstruction каждого запроса.
	DefaultSystemPrompt = "Ты — полезный ассистент в мобильном чате. " +
		"Отвечай на языке пользователя, по делу и без воды. " +
		"Для форматирования используй Markdown: заголовки, списки, блоки кода с указанием языка."

	maxSSELine   = 1 << 20 // bufio.Scanner по умолчанию режет строки длиннее 64 KB
	maxErrorBody = 4 << 10 // сколько тела ответа с ошибкой попадает в текст ошибки
)

// Gemini стримит ответ через streamGenerateContent (HTTP SSE).
// SDK не используется: запрос — один POST, ответ — строки "data: {...}".
type Gemini struct {
	APIKey       string
	Model        string
	SystemPrompt string       // пусто — без systemInstruction
	BaseURL      string       // по умолчанию GeminiBaseURL
	HTTPClient   *http.Client // по умолчанию — клиент без общего Timeout
}

// NewGemini возвращает провайдера с системным промптом по умолчанию.
func NewGemini(apiKey, model string) *Gemini {
	return &Gemini{
		APIKey:       apiKey,
		Model:        model,
		SystemPrompt: DefaultSystemPrompt,
		BaseURL:      GeminiBaseURL,
		HTTPClient:   newStreamingClient(),
	}
}

// newStreamingClient — http.Client без Timeout: общий таймаут оборвал бы длинный
// стрим. Ответ ограничен только ctx генерации. ResponseHeaderTimeout не даёт
// зависнуть, если сервер принял запрос и молчит.
func newStreamingClient() *http.Client {
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.ResponseHeaderTimeout = 60 * time.Second
	tr.DialContext = (&net.Dialer{Timeout: 10 * time.Second, KeepAlive: 30 * time.Second}).DialContext
	return &http.Client{Transport: tr}
}

func (g *Gemini) Name() string { return g.Model }

func (g *Gemini) Stream(ctx context.Context, history []Message, onDelta func(string)) error {
	body, err := json.Marshal(g.request(history))
	if err != nil {
		return fmt.Errorf("gemini: encode request: %w", err)
	}

	base := g.BaseURL
	if base == "" {
		base = GeminiBaseURL
	}
	url := base + "/models/" + g.Model + ":streamGenerateContent?alt=sse"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(body))
	if err != nil {
		return fmt.Errorf("gemini: new request: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "text/event-stream")
	req.Header.Set("x-goog-api-key", g.APIKey) // не в URL: URL попадает в тексты ошибок

	client := g.HTTPClient
	if client == nil {
		client = http.DefaultClient
	}
	resp, err := client.Do(req)
	if err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("gemini: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		return statusError(resp)
	}

	err = readSSE(resp.Body, func(data []byte) error { return handleChunk(data, onDelta) })
	if ctx.Err() != nil {
		// Отмена закрывает тело ответа, и чтение падает с ошибкой сети.
		// По контракту Provider возвращаем ctx.Err().
		return ctx.Err()
	}
	if errors.Is(err, errStreamFinished) {
		return nil
	}
	if err == nil {
		// Тело закончилось без finishReason — соединение оборвалось посреди ответа.
		return errors.New("gemini: stream ended without finishReason")
	}
	return err
}

// --- запрос ---

type geminiPart struct {
	Text    string `json:"text,omitempty"`
	Thought bool   `json:"thought,omitempty"` // часть с «мыслями» модели — пользователю не показываем
}

type geminiContent struct {
	Role  string       `json:"role,omitempty"`
	Parts []geminiPart `json:"parts"`
}

type geminiRequest struct {
	SystemInstruction *geminiContent  `json:"systemInstruction,omitempty"`
	Contents          []geminiContent `json:"contents"`
}

func (g *Gemini) request(history []Message) geminiRequest {
	r := geminiRequest{Contents: toContents(history)}
	if g.SystemPrompt != "" {
		r.SystemInstruction = &geminiContent{Parts: []geminiPart{{Text: g.SystemPrompt}}}
	}
	return r
}

// toContents переводит историю в contents Gemini:
//   - роль ассистента в Gemini — "model";
//   - подряд идущие сообщения одной роли склеиваются в один content с несколькими
//     parts. Так бывает, когда ответ отменили до первого токена: пустой ответ
//     в историю не попадает, и два вопроса оказываются рядом;
//   - ведущие ответы модели отбрасываются: история обрезана лимитом и может
//     начаться с ответа, а диалог должен начинаться с пользователя.
func toContents(history []Message) []geminiContent {
	var out []geminiContent
	for _, m := range history {
		role := "user"
		if m.Role == RoleAssistant {
			role = "model"
		}
		if len(out) == 0 && role == "model" {
			continue
		}
		if n := len(out); n > 0 && out[n-1].Role == role {
			out[n-1].Parts = append(out[n-1].Parts, geminiPart{Text: m.Text})
			continue
		}
		out = append(out, geminiContent{Role: role, Parts: []geminiPart{{Text: m.Text}}})
	}
	return out
}

// --- ответ ---

type geminiChunk struct {
	Candidates []struct {
		Content      geminiContent `json:"content"`
		FinishReason string        `json:"finishReason"`
	} `json:"candidates"`
	PromptFeedback *struct {
		BlockReason string `json:"blockReason"`
	} `json:"promptFeedback"`
	Error *geminiError `json:"error"`
}

type geminiError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
	Status  string `json:"status"`
}

// errStreamFinished — служебная ошибка: пришёл finishReason, дальше читать нечего.
var errStreamFinished = errors.New("stream finished")

// handleChunk разбирает одно SSE-событие: отдаёт текст в onDelta
// и решает, закончен ли ответ и с каким итогом.
func handleChunk(data []byte, onDelta func(string)) error {
	var c geminiChunk
	if err := json.Unmarshal(data, &c); err != nil {
		return fmt.Errorf("gemini: decode chunk: %w", err)
	}
	if c.Error != nil {
		return c.Error.err()
	}
	if c.PromptFeedback != nil && c.PromptFeedback.BlockReason != "" {
		return fmt.Errorf("gemini: prompt blocked: %s", c.PromptFeedback.BlockReason)
	}
	if len(c.Candidates) == 0 {
		return nil // например, чанк только с usageMetadata
	}

	cand := c.Candidates[0]
	for _, p := range cand.Content.Parts {
		if !p.Thought && p.Text != "" {
			onDelta(p.Text)
		}
	}

	switch cand.FinishReason {
	case "", "FINISH_REASON_UNSPECIFIED":
		return nil // ответ продолжается
	case "STOP", "MAX_TOKENS":
		// MAX_TOKENS: ответ обрезан лимитом модели, но текст осмысленный — сохраняем как есть.
		return errStreamFinished
	default:
		// SAFETY, RECITATION, BLOCKLIST, PROHIBITED_CONTENT, SPII, OTHER…
		return fmt.Errorf("gemini: finish reason %s", cand.FinishReason)
	}
}

func (e *geminiError) err() error {
	err := fmt.Errorf("gemini: %d %s: %s", e.Code, e.Status, e.Message)
	if e.Code == http.StatusTooManyRequests || e.Status == "RESOURCE_EXHAUSTED" {
		return fmt.Errorf("%w (%w)", ErrRateLimited, err)
	}
	return err
}

// statusError превращает не-2xx ответ в ошибку с телом: в нём Google объясняет
// причину (неверный ключ, нет модели, регион). Сессия пишет ошибку в лог.
func statusError(resp *http.Response) error {
	raw, _ := io.ReadAll(io.LimitReader(resp.Body, maxErrorBody))

	var wrapped struct {
		Error *geminiError `json:"error"`
	}
	if json.Unmarshal(raw, &wrapped) == nil && wrapped.Error != nil {
		if wrapped.Error.Code == 0 {
			wrapped.Error.Code = resp.StatusCode
		}
		err := wrapped.Error.err()
		if resp.StatusCode == http.StatusTooManyRequests && !errors.Is(err, ErrRateLimited) {
			return fmt.Errorf("%w (%w)", ErrRateLimited, err)
		}
		return err
	}

	err := fmt.Errorf("gemini: HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(raw)))
	if resp.StatusCode == http.StatusTooManyRequests {
		return fmt.Errorf("%w (%w)", ErrRateLimited, err)
	}
	return err
}

// readSSE читает поток Server-Sent Events и вызывает onEvent с данными каждого
// события. Строки "data:" одного события склеиваются через "\n" (по спецификации),
// событие заканчивается пустой строкой. Комментарии и прочие поля пропускаются.
// Ошибка из onEvent прерывает чтение и возвращается как есть.
func readSSE(r io.Reader, onEvent func(data []byte) error) error {
	sc := bufio.NewScanner(r)
	sc.Buffer(make([]byte, 64<<10), maxSSELine)

	var data []byte
	hasData := false
	dispatch := func() error {
		if !hasData {
			return nil
		}
		err := onEvent(data)
		data, hasData = data[:0], false
		return err
	}

	for sc.Scan() {
		line := sc.Bytes() // ScanLines уже срезал \r\n
		if len(line) == 0 {
			if err := dispatch(); err != nil {
				return err
			}
			continue
		}
		field, value, _ := bytes.Cut(line, []byte(":"))
		if string(field) != "data" {
			continue // ":комментарий", event:, id:, retry:
		}
		value = bytes.TrimPrefix(value, []byte(" "))
		if hasData {
			data = append(data, '\n')
		}
		data = append(data, value...)
		hasData = true
	}
	if err := sc.Err(); err != nil {
		return fmt.Errorf("gemini: read stream: %w", err)
	}
	// Последнее событие без завершающей пустой строки.
	return dispatch()
}
