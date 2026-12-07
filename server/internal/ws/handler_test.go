// End-to-end тесты WebSocket-сессии: настоящий HTTP-сервер (httptest),
// настоящий websocket.Dialer, SQLite в памяти и та же связка, что в main:
// httpapi.RequireAuth → ws.Handler → chat.Session.
package ws_test

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"

	"github.com/evendelger/ai_chat/server/internal/httpapi"
	"github.com/evendelger/ai_chat/server/internal/llm"
	"github.com/evendelger/ai_chat/server/internal/protocol"
	"github.com/evendelger/ai_chat/server/internal/store"
	"github.com/evendelger/ai_chat/server/internal/ws"
)

const (
	testToken   = "secret"
	readTimeout = 5 * time.Second // сколько клиент ждёт очередное сообщение
)

// --- провайдеры ---

type streamFunc func(ctx context.Context, history []llm.Message, onDelta func(string)) error

// fakeProvider ведёт себя так, как скажет тест.
type fakeProvider streamFunc

func (fakeProvider) Name() string { return "fake" }

func (p fakeProvider) Stream(ctx context.Context, history []llm.Message, onDelta func(string)) error {
	return p(ctx, history, onDelta)
}

// reply отдаёт deltas и возвращает err.
func reply(err error, deltas ...string) fakeProvider {
	return func(_ context.Context, _ []llm.Message, onDelta func(string)) error {
		for _, d := range deltas {
			onDelta(d)
		}
		return err
	}
}

// blockAfter отдаёт deltas и ждёт отмены: генерация «висит», пока её не отменят
// клиент, обрыв соединения или остановка сервера.
func blockAfter(deltas ...string) fakeProvider {
	return func(ctx context.Context, _ []llm.Message, onDelta func(string)) error {
		for _, d := range deltas {
			onDelta(d)
		}
		<-ctx.Done()
		return ctx.Err()
	}
}

// --- окружение ---

type env struct {
	t        *testing.T
	srv      *httptest.Server
	store    *store.Store
	handler  *ws.Handler
	provider llm.Provider
	shutdown context.CancelFunc // имитирует SIGTERM: отменяет контекст всех запросов
}

func newEnv(t *testing.T, p llm.Provider) *env {
	t.Helper()
	st, err := store.Open(context.Background(), ":memory:")
	if err != nil {
		t.Fatalf("store.Open: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })

	h := ws.NewHandler(p, st)
	mux := http.NewServeMux()
	mux.Handle("GET /ws", httpapi.RequireAuth(testToken, h))

	// Как в main: контекст запросов наследует общий ctx, его отмена закрывает сессии.
	base, shutdown := context.WithCancel(context.Background())
	srv := httptest.NewUnstartedServer(mux)
	srv.Config.BaseContext = func(net.Listener) context.Context { return base }
	srv.Start()

	e := &env{t: t, srv: srv, store: st, handler: h, provider: p, shutdown: shutdown}
	// Выполняется раньше закрытия БД (Cleanup — LIFO): сначала дожидаемся,
	// пока сессии сохранят ответы.
	t.Cleanup(func() {
		shutdown()
		srv.Close()
		e.waitSessions()
	})
	return e
}

// waitSessions ждёт, пока все сессии закроются и генерации сохранят итог в БД.
func (e *env) waitSessions() {
	e.t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), readTimeout)
	defer cancel()
	if err := e.handler.Wait(ctx); err != nil {
		e.t.Fatalf("sessions did not finish: %v", err)
	}
}

func (e *env) wsURL() string { return "ws" + strings.TrimPrefix(e.srv.URL, "http") + "/ws" }

func authHeader(token, clientID string) http.Header {
	h := http.Header{}
	if token != "" {
		h.Set("Authorization", "Bearer "+token)
	}
	if clientID != "" {
		h.Set("X-Client-Id", clientID)
	}
	return h
}

// dial подключается как clientID и проверяет, что первым пришёл ready.
func (e *env) dial(clientID string) *client {
	e.t.Helper()
	conn, _, err := websocket.DefaultDialer.Dial(e.wsURL(), authHeader(testToken, clientID))
	if err != nil {
		e.t.Fatalf("dial: %v", err)
	}
	c := &client{t: e.t, conn: conn}
	e.t.Cleanup(func() { _ = conn.Close() })

	if m := c.expect(protocol.TypeReady); m.Model != e.provider.Name() {
		e.t.Fatalf("ready.model = %q, want %q", m.Model, e.provider.Name())
	}
	return c
}

// msg — сообщение без времени: так удобнее сравнивать.
type msg struct{ ID, Role, Content, Status string }

func (e *env) messages(clientID, chatID string) []msg {
	e.t.Helper()
	got, err := e.store.GetMessages(context.Background(), clientID, chatID)
	if err != nil {
		e.t.Fatalf("GetMessages: %v", err)
	}
	out := make([]msg, len(got))
	for i, m := range got {
		out[i] = msg{m.ID, m.Role, m.Content, m.Status}
	}
	return out
}

func (e *env) assertMessages(clientID, chatID string, want []msg) {
	e.t.Helper()
	if got := e.messages(clientID, chatID); !slices.Equal(got, want) {
		e.t.Fatalf("messages in db:\n got %+v\nwant %+v", got, want)
	}
}

// --- клиент ---

type client struct {
	t    *testing.T
	conn *websocket.Conn
}

func (c *client) send(m protocol.ClientMsg) {
	c.t.Helper()
	if err := c.conn.WriteJSON(m); err != nil {
		c.t.Fatalf("write: %v", err)
	}
}

func (c *client) sendRaw(typ int, data string) {
	c.t.Helper()
	if err := c.conn.WriteMessage(typ, []byte(data)); err != nil {
		c.t.Fatalf("write: %v", err)
	}
}

func (c *client) userMessage(id, chatID, text string) {
	c.t.Helper()
	c.send(protocol.ClientMsg{Type: protocol.TypeUserMessage, ID: id, ChatID: chatID, Text: text})
}

func (c *client) cancel(id string) {
	c.t.Helper()
	c.send(protocol.ClientMsg{Type: protocol.TypeCancel, ID: id})
}

// cancelKeep — cancel от клиента, показавшего keep символов ответа.
func (c *client) cancelKeep(id string, keep int) {
	c.t.Helper()
	c.send(protocol.ClientMsg{Type: protocol.TypeCancel, ID: id, Keep: &keep})
}

// readRaw возвращает кадр как есть, без разбора JSON.
func (c *client) readRaw() []byte {
	c.t.Helper()
	_ = c.conn.SetReadDeadline(time.Now().Add(readTimeout))
	typ, data, err := c.conn.ReadMessage()
	if err != nil {
		c.t.Fatalf("read: %v", err)
	}
	if typ != websocket.TextMessage {
		c.t.Fatalf("message type = %d, want text", typ)
	}
	return data
}

func (c *client) read() protocol.ServerMsg {
	c.t.Helper()
	data := c.readRaw()
	var m protocol.ServerMsg
	if err := json.Unmarshal(data, &m); err != nil {
		c.t.Fatalf("decode %q: %v", data, err)
	}
	return m
}

func (c *client) expect(typ string) protocol.ServerMsg {
	c.t.Helper()
	m := c.read()
	if m.Type != typ {
		c.t.Fatalf("got %+v, want type %q", m, typ)
	}
	return m
}

func (c *client) expectError(id string, code protocol.ErrorCode) protocol.ServerMsg {
	c.t.Helper()
	m := c.expect(protocol.TypeError)
	if m.ID != id || m.Code != code {
		c.t.Fatalf("got error %+v, want id %q code %q", m, id, code)
	}
	return m
}

func (c *client) expectDone(id, reason string) {
	c.t.Helper()
	if m := c.expect(protocol.TypeDone); m.ID != id || m.Reason != reason {
		c.t.Fatalf("got %+v, want done id %q reason %q", m, id, reason)
	}
}

// turn отправляет вопрос и читает ответ до done{complete}.
// Возвращает chat_id и id ассистентского сообщения.
func (c *client) turn(id, chatID, text string) (string, string) {
	c.t.Helper()
	c.userMessage(id, chatID, text)
	if chatID == "" {
		chatID = c.expect(protocol.TypeChatCreated).ChatID
	}
	start := c.expect(protocol.TypeStart)
	if start.ID != id || start.ChatID != chatID {
		c.t.Fatalf("start = %+v, want id %q chat %q", start, id, chatID)
	}
	for {
		m := c.read()
		switch {
		case m.Type == protocol.TypeToken && m.ID == id:
		case m.Type == protocol.TypeDone && m.ID == id && m.Reason == protocol.ReasonComplete:
			return chatID, start.MessageID
		default:
			c.t.Fatalf("unexpected %+v while waiting for done of %q", m, id)
		}
	}
}

// --- тесты ---

func TestAuthBeforeUpgrade(t *testing.T) {
	e := newEnv(t, &llm.Mock{})
	tests := []struct {
		name, token, clientID string
		wantStatus            int
	}{
		{"no token", "", "c1", http.StatusUnauthorized},
		{"wrong token", "nope", "c1", http.StatusUnauthorized},
		{"no client id", testToken, "", http.StatusBadRequest},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			conn, res, err := websocket.DefaultDialer.Dial(e.wsURL(), authHeader(tt.token, tt.clientID))
			if err == nil {
				_ = conn.Close()
				t.Fatal("dial succeeded, want handshake error")
			}
			if !errors.Is(err, websocket.ErrBadHandshake) || res == nil || res.StatusCode != tt.wantStatus {
				t.Fatalf("err = %v, response %v; want bad handshake with %d", err, res, tt.wantStatus)
			}
		})
	}
}

func TestStream(t *testing.T) {
	e := newEnv(t, &llm.Mock{}) // нулевые задержки: отвечает мгновенно
	c := e.dial("c1")

	c.userMessage("r1", "", "  привет  ")

	created := c.expect(protocol.TypeChatCreated)
	if created.ID != "r1" || created.ChatID == "" || created.Title != "привет" {
		t.Fatalf("chat_created = %+v", created)
	}
	start := c.expect(protocol.TypeStart)
	if start.ID != "r1" || start.ChatID != created.ChatID || start.MessageID == "" {
		t.Fatalf("start = %+v", start)
	}

	var answer strings.Builder
	tokens := 0
	for done := false; !done; {
		switch m := c.read(); {
		case m.Type == protocol.TypeToken && m.ID == "r1" && m.Delta != "":
			answer.WriteString(m.Delta)
			tokens++
		case m.Type == protocol.TypeDone && m.ID == "r1" && m.Reason == protocol.ReasonComplete:
			done = true
		default:
			t.Fatalf("unexpected %+v", m)
		}
	}
	if tokens < 2 {
		t.Errorf("got %d tokens, want a stream of several", tokens)
	}
	// Mock цитирует вопрос: ответ относится к нашему запросу, текст сохранён без пробелов по краям.
	if !strings.Contains(answer.String(), "> привет\n") {
		t.Errorf("answer does not quote the question:\n%s", answer.String())
	}
	e.assertMessages("c1", created.ChatID, []msg{
		{"r1", store.RoleUser, "привет", store.StatusComplete},
		{start.MessageID, store.RoleAssistant, answer.String(), store.StatusComplete},
	})

	chats, err := e.store.ListChats(context.Background(), "c1")
	if err != nil || len(chats) != 1 || chats[0].ID != created.ChatID || chats[0].Title != "привет" {
		t.Fatalf("ListChats = %+v, %v", chats, err)
	}
}

// JSON идёт без HTML-экранирования: иначе каждый «>», «<» и «&» в markdown
// уходил бы как \u003e и т. п. json.Unmarshal это скрыл бы, поэтому смотрим сырой кадр.
func TestNoHTMLEscaping(t *testing.T) {
	const delta = "> цитата & <b>"
	e := newEnv(t, reply(nil, delta))
	c := e.dial("c1")

	c.userMessage("r1", "", "вопрос")
	c.expect(protocol.TypeChatCreated)
	c.expect(protocol.TypeStart)
	if raw := string(c.readRaw()); !strings.Contains(raw, `"delta":"`+delta+`"`) {
		t.Errorf("token frame = %s, want unescaped delta %q", raw, delta)
	}
	c.expectDone("r1", protocol.ReasonComplete)
}

func TestHistoryGoesToProvider(t *testing.T) {
	calls := make(chan []llm.Message, 2)
	e := newEnv(t, fakeProvider(func(_ context.Context, history []llm.Message, onDelta func(string)) error {
		calls <- slices.Clone(history)
		onDelta(fmt.Sprintf("ответ на %d", len(history)))
		return nil
	}))
	c := e.dial("c1")

	chatID, _ := c.turn("r1", "", "первый")
	// В существующий чат: chat_created не приходит, turn сразу ждёт start.
	c.turn("r2", chatID, "второй")

	if got, want := <-calls, []llm.Message{{Role: llm.RoleUser, Text: "первый"}}; !slices.Equal(got, want) {
		t.Errorf("first history = %+v, want %+v", got, want)
	}
	want := []llm.Message{
		{Role: llm.RoleUser, Text: "первый"},
		{Role: llm.RoleAssistant, Text: "ответ на 1"},
		{Role: llm.RoleUser, Text: "второй"},
	}
	if got := <-calls; !slices.Equal(got, want) {
		t.Errorf("second history = %+v, want %+v", got, want)
	}
}

func TestCancel(t *testing.T) {
	tests := []struct {
		name   string
		deltas []string
	}{
		{"after tokens", []string{"частичный ", "ответ"}},
		{"before first token", nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newEnv(t, blockAfter(tt.deltas...))
			c := e.dial("c1")

			c.userMessage("r1", "", "вопрос")
			chatID := c.expect(protocol.TypeChatCreated).ChatID
			start := c.expect(protocol.TypeStart)
			for _, d := range tt.deltas {
				if m := c.expect(protocol.TypeToken); m.Delta != d {
					t.Fatalf("token = %q, want %q", m.Delta, d)
				}
			}
			c.cancel("r1")
			c.expectDone("r1", protocol.ReasonCancelled)

			// Вопрос остаётся в истории, частичный ответ — со статусом cancelled.
			e.assertMessages("c1", chatID, []msg{
				{"r1", store.RoleUser, "вопрос", store.StatusComplete},
				{start.MessageID, store.RoleAssistant, strings.Join(tt.deltas, ""), store.StatusCancelled},
			})
		})
	}
}

// Клиент печатает ответ медленнее, чем тот приходит. «Стоп» присылает, сколько
// символов пользователь увидел, и ответ сохраняется только до них.
func TestCancelKeepsWhatClientShowed(t *testing.T) {
	t.Run("during generation", func(t *testing.T) {
		e := newEnv(t, blockAfter("Здрав", "ствуйте"))
		c := e.dial("c1")

		c.userMessage("r1", "", "вопрос")
		chatID := c.expect(protocol.TypeChatCreated).ChatID
		start := c.expect(protocol.TypeStart)
		c.expect(protocol.TypeToken)
		c.expect(protocol.TypeToken)
		c.cancelKeep("r1", 3)
		c.expectDone("r1", protocol.ReasonCancelled)

		e.assertMessages("c1", chatID, []msg{
			{"r1", store.RoleUser, "вопрос", store.StatusComplete},
			{start.MessageID, store.RoleAssistant, "Здр", store.StatusCancelled},
		})
	})

	t.Run("after done", func(t *testing.T) {
		calls := make(chan []llm.Message, 2)
		e := newEnv(t, fakeProvider(func(_ context.Context, history []llm.Message, onDelta func(string)) error {
			calls <- slices.Clone(history)
			onDelta("полный ответ")
			return nil
		}))
		c := e.dial("c1")

		chatID, answerID := c.turn("r1", "", "первый")
		<-calls
		// Генерация кончилась: отменять нечего, done уже пришёл. Ответ
		// обрезается до следующей команды — следующий вопрос уходит в модель
		// уже с обрезанным ответом.
		c.cancelKeep("r1", 6)
		_, secondID := c.turn("r2", chatID, "второй")

		want := []llm.Message{
			{Role: llm.RoleUser, Text: "первый"},
			{Role: llm.RoleAssistant, Text: "полный"},
			{Role: llm.RoleUser, Text: "второй"},
		}
		if got := <-calls; !slices.Equal(got, want) {
			t.Errorf("second history = %+v, want %+v", got, want)
		}

		// Ход уже не последний: поздний cancel ничего не меняет.
		c.cancelKeep("r1", 1)
		c.turn("r3", chatID, "третий")
		got := e.messages("c1", chatID)
		if len(got) != 6 ||
			got[1] != (msg{answerID, store.RoleAssistant, "полный", store.StatusCancelled}) ||
			got[3] != (msg{secondID, store.RoleAssistant, "полный ответ", store.StatusComplete}) {
			t.Errorf("messages = %+v", got)
		}
	})
}

func TestBusy(t *testing.T) {
	e := newEnv(t, blockAfter("кусок"))
	c := e.dial("c1")

	c.userMessage("r1", "", "первый")
	chatID := c.expect(protocol.TypeChatCreated).ChatID
	start1 := c.expect(protocol.TypeStart)
	c.expect(protocol.TypeToken)

	c.userMessage("r2", chatID, "второй")
	c.expectError("r2", protocol.CodeBusy)

	c.cancel("r1")
	c.expectDone("r1", protocol.ReasonCancelled)

	// Генерация освобождается до отправки done: следующий вопрос, отправленный
	// сразу после done, не получает busy.
	c.userMessage("r3", chatID, "третий")
	start3 := c.expect(protocol.TypeStart)
	if start3.ID != "r3" {
		t.Fatalf("start = %+v, want id r3", start3)
	}
	c.expect(protocol.TypeToken)
	c.cancel("r3")
	c.expectDone("r3", protocol.ReasonCancelled)

	// Отклонённый r2 в базу не попал.
	e.assertMessages("c1", chatID, []msg{
		{"r1", store.RoleUser, "первый", store.StatusComplete},
		{start1.MessageID, store.RoleAssistant, "кусок", store.StatusCancelled},
		{"r3", store.RoleUser, "третий", store.StatusComplete},
		{start3.MessageID, store.RoleAssistant, "кусок", store.StatusCancelled},
	})
}

func TestProviderError(t *testing.T) {
	// Текст внутренней ошибки не должен уйти клиенту.
	const secret = "upstream said: key AIza... is invalid"
	tests := []struct {
		name     string
		provider fakeProvider
		wantCode protocol.ErrorCode
		// nil — ход удалён; иначе ожидаемый текст и статус ответа.
		wantAnswer *msg
	}{
		{
			name:     "rate limited before first token",
			provider: reply(fmt.Errorf("gemini: 429 (%w)", llm.ErrRateLimited)),
			wantCode: protocol.CodeRateLimited,
		},
		{
			name:     "failure before first token",
			provider: reply(errors.New(secret)),
			wantCode: protocol.CodeProviderError,
		},
		{
			name:       "failure after tokens",
			provider:   reply(errors.New(secret), "начало ", "ответа"),
			wantCode:   protocol.CodeProviderError,
			wantAnswer: &msg{Content: "начало ответа", Status: store.StatusError},
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newEnv(t, tt.provider)
			c := e.dial("c1")

			c.userMessage("r1", "", "вопрос")
			chatID := c.expect(protocol.TypeChatCreated).ChatID
			start := c.expect(protocol.TypeStart)
			var failure protocol.ServerMsg
			for failure.Type == "" {
				switch m := c.read(); m.Type {
				case protocol.TypeToken:
				case protocol.TypeError:
					failure = m
				default:
					t.Fatalf("unexpected %+v before error", m)
				}
			}
			if failure.ID != "r1" || failure.Code != tt.wantCode {
				t.Fatalf("error = %+v, want id r1 code %q", failure, tt.wantCode)
			}
			if strings.Contains(failure.Message, secret) {
				t.Errorf("provider error leaked to client: %q", failure.Message)
			}

			if tt.wantAnswer == nil {
				// Вопрос не попадает в историю, но чат остаётся: клиент знает его id и повторит запрос.
				e.assertMessages("c1", chatID, []msg{})
			} else {
				e.assertMessages("c1", chatID, []msg{
					{"r1", store.RoleUser, "вопрос", store.StatusComplete},
					{start.MessageID, store.RoleAssistant, tt.wantAnswer.Content, tt.wantAnswer.Status},
				})
			}
		})
	}
}

func TestClientDisconnectInterrupts(t *testing.T) {
	e := newEnv(t, blockAfter("частичный ответ"))
	c := e.dial("c1")

	c.userMessage("r1", "", "вопрос")
	chatID := c.expect(protocol.TypeChatCreated).ChatID
	start := c.expect(protocol.TypeStart)
	c.expect(protocol.TypeToken)

	// Обрыв без close-фрейма, как при потере сети.
	_ = c.conn.Close()
	e.waitSessions()

	e.assertMessages("c1", chatID, []msg{
		{"r1", store.RoleUser, "вопрос", store.StatusComplete},
		{start.MessageID, store.RoleAssistant, "частичный ответ", store.StatusInterrupted},
	})
}

func TestServerShutdownInterrupts(t *testing.T) {
	e := newEnv(t, blockAfter("частичный ответ"))
	c := e.dial("c1")

	c.userMessage("r1", "", "вопрос")
	chatID := c.expect(protocol.TypeChatCreated).ChatID
	start := c.expect(protocol.TypeStart)
	c.expect(protocol.TypeToken)

	e.shutdown()

	// Сервер закрывает соединение сам, с кодом 1001, а не просто рвёт TCP.
	_ = c.conn.SetReadDeadline(time.Now().Add(readTimeout))
	_, _, err := c.conn.ReadMessage()
	if !websocket.IsCloseError(err, websocket.CloseGoingAway) {
		t.Fatalf("read after shutdown: %v, want close 1001", err)
	}
	e.waitSessions()

	e.assertMessages("c1", chatID, []msg{
		{"r1", store.RoleUser, "вопрос", store.StatusComplete},
		{start.MessageID, store.RoleAssistant, "частичный ответ", store.StatusInterrupted},
	})
}

func TestBadRequests(t *testing.T) {
	e := newEnv(t, reply(nil, "ok"))
	foreignChat, _ := e.dial("c2").turn("f1", "", "чужой чат")
	c := e.dial("c1")
	ownChat, answerID := c.turn("dup", "", "свой чат")

	userMessage := func(id, chatID, text string) string {
		b, _ := json.Marshal(protocol.ClientMsg{Type: protocol.TypeUserMessage, ID: id, ChatID: chatID, Text: text})
		return string(b)
	}
	tests := []struct {
		name     string
		binary   bool
		data     string
		wantID   string
		wantCode protocol.ErrorCode
	}{
		{"invalid json", false, `{"type":`, "", protocol.CodeBadRequest},
		{"binary frame", true, userMessage("b1", "", "x"), "", protocol.CodeBadRequest},
		{"no id", false, `{"type":"user_message","text":"x"}`, "", protocol.CodeBadRequest},
		{"id too long", false, userMessage(strings.Repeat("x", 129), "", "x"), "", protocol.CodeBadRequest},
		{"unknown type", false, `{"type":"hello","id":"u1"}`, "u1", protocol.CodeBadRequest},
		{"negative keep", false, `{"type":"cancel","id":"dup","keep":-1}`, "dup", protocol.CodeBadRequest},
		{"empty text", false, userMessage("e1", "", " \n\t "), "e1", protocol.CodeBadRequest},
		{"chat_id too long", false, userMessage("l1", strings.Repeat("x", 129), "x"), "l1", protocol.CodeBadRequest},
		{"missing chat", false, userMessage("m1", "no-such-chat", "x"), "m1", protocol.CodeNotFound},
		{"foreign chat", false, userMessage("f2", foreignChat, "x"), "f2", protocol.CodeNotFound},
		{"duplicate id", false, userMessage("dup", ownChat, "x"), "dup", protocol.CodeBadRequest},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			typ := websocket.TextMessage
			if tt.binary {
				typ = websocket.BinaryMessage
			}
			c.sendRaw(typ, tt.data)
			c.expectError(tt.wantID, tt.wantCode)
		})
	}

	// cancel неизвестного или уже завершённого запроса молча игнорируется:
	// следующим сообщением после него будет start нового хода, а не ошибка.
	c.cancel("unknown")
	c.cancel("dup")
	c.turn("r2", ownChat, "ещё")

	// Отклонённые запросы ничего не записали и не тронули чужой чат.
	got := e.messages("c1", ownChat)
	if len(got) != 4 || got[0] != (msg{"dup", store.RoleUser, "свой чат", store.StatusComplete}) ||
		got[1] != (msg{answerID, store.RoleAssistant, "ok", store.StatusComplete}) || got[2].ID != "r2" {
		t.Errorf("own chat messages = %+v", got)
	}
	if got := e.messages("c2", foreignChat); len(got) != 2 {
		t.Errorf("foreign chat messages = %+v, want 2", got)
	}
}

func TestClientPing(t *testing.T) {
	e := newEnv(t, &llm.Mock{})
	c := e.dial("c1")

	pongs := make(chan string, 1)
	c.conn.SetPongHandler(func(data string) error {
		pongs <- data
		return nil
	})
	if err := c.conn.WriteControl(websocket.PingMessage, []byte("hi"), time.Now().Add(readTimeout)); err != nil {
		t.Fatalf("ping: %v", err)
	}
	// Сервер отвечает на ping сразу, пока читает сокет, — раньше, чем на следующее
	// сообщение. Pong-хендлер клиента срабатывает внутри read.
	c.sendRaw(websocket.TextMessage, "{")
	c.expectError("", protocol.CodeBadRequest)

	select {
	case data := <-pongs:
		if data != "hi" {
			t.Errorf("pong payload = %q, want %q", data, "hi")
		}
	default:
		t.Fatal("no pong for client ping")
	}
}
