// Package chat — WebSocket-сессия: принимает команды клиента, запускает
// генерацию ответа и стримит токены. Устройство — server/README.md,
// раздел «Сессия».
package chat

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"

	"github.com/evendelger/ai_chat/server/internal/llm"
	"github.com/evendelger/ai_chat/server/internal/protocol"
	"github.com/evendelger/ai_chat/server/internal/store"
)

const (
	maxMessageSize = 64 << 10         // лимит входящего сообщения
	pongWait       = 60 * time.Second // столько ждём любой активности клиента
	pingPeriod     = 54 * time.Second // < pongWait: pong успевает прийти до дедлайна
	writeWait      = 10 * time.Second // таймаут записи одного сообщения
	outBuffer      = 64               // буфер исходящих сообщений
	historyLimit   = 30               // сколько сообщений истории уходит в модель
	dbTimeout      = 5 * time.Second  // таймаут одной операции с БД
	maxIDLen       = 128              // id запроса и chat_id
)

// errCancelledByClient — причина отмены генерации командой cancel.
// По ней отмена клиентом (cancelled) отличается от закрытия сессии (interrupted).
var errCancelledByClient = errors.New("cancelled by client")

// Store — то, что сессия берёт из хранилища. Реализует *store.Store.
type Store interface {
	CreateChat(ctx context.Context, clientID, title string) (store.Chat, error)
	BeginTurn(ctx context.Context, clientID, chatID, userMsgID, text string) (string, error)
	FinishMessage(ctx context.Context, id, content, status string) error
	DeleteTurn(ctx context.Context, userMsgID, assistantMsgID string) error
	CutAnswer(ctx context.Context, clientID, userMsgID string, keep int) (bool, error)
	History(ctx context.Context, chatID string, limit int) ([]store.Message, error)
}

// Session обслуживает одно WebSocket-подключение.
//
// Горутины:
//   - readLoop (горутина Run) читает команды и запускает/отменяет генерацию;
//   - writeLoop — единственный, кто пишет в conn данные; там же ping;
//   - generate — одна на запрос, шлёт сообщения через send.
type Session struct {
	conn     *websocket.Conn
	provider llm.Provider
	store    Store
	clientID string
	log      *slog.Logger

	// ctx живёт, пока живо соединение. Отменяется, когда readLoop или writeLoop
	// получили ошибку, либо когда останавливается сервер.
	ctx    context.Context
	cancel context.CancelFunc
	out    chan protocol.ServerMsg // не закрывается: в него может писать генерация

	mu     sync.Mutex
	active *generation    // текущая генерация, nil — свободна
	gens   sync.WaitGroup // запущенные generate
}

type generation struct {
	id     string
	cancel context.CancelCauseFunc
	// keep — под Session.mu: сколько символов ответа клиент успел показать,
	// когда нажал «Стоп». nil — отмены с keep не было.
	keep *int
}

// NewSession создаёт сессию поверх уже открытого соединения.
// ctx — контекст HTTP-запроса: при остановке сервера он отменяется,
// и сессия закрывается вместе с генерацией.
func NewSession(ctx context.Context, conn *websocket.Conn, provider llm.Provider, st Store, clientID string, log *slog.Logger) *Session {
	ctx, cancel := context.WithCancel(ctx)
	return &Session{
		conn:     conn,
		provider: provider,
		store:    st,
		clientID: clientID,
		log:      log,
		ctx:      ctx,
		cancel:   cancel,
		out:      make(chan protocol.ServerMsg, outBuffer),
	}
}

// Run обслуживает соединение до его закрытия и закрывает conn.
// Возвращается, только когда генерация сохранила результат в БД:
// после Run хранилище можно закрывать.
func (s *Session) Run() {
	writeDone := make(chan struct{})
	go func() {
		defer close(writeDone)
		s.writeLoop()
	}()

	s.send(protocol.Ready(s.provider.Name()))
	s.readLoop()

	// Порядок завершения: отмена ctx → генерация останавливается и сохраняет
	// частичный ответ (interrupted) → writeLoop выходит и закрывает conn.
	s.cancel()
	<-writeDone
	s.gens.Wait()
}

// send ставит сообщение в очередь writeLoop. Не блокируется навсегда:
// когда сессия закрыта, writeLoop канал уже не читает, и сообщение отбрасывается.
func (s *Session) send(m protocol.ServerMsg) {
	select {
	case s.out <- m:
	case <-s.ctx.Done():
	}
}

func (s *Session) readLoop() {
	s.conn.SetReadLimit(maxMessageSize)
	extend := func() { _ = s.conn.SetReadDeadline(time.Now().Add(pongWait)) }
	extend()
	s.conn.SetPongHandler(func(string) error { extend(); return nil })
	// Клиент (Dart, pingInterval) сам шлёт ping — это тоже признак жизни.
	// Pong уходит через WriteControl: gorilla разрешает вызывать его
	// параллельно с записью данных в writeLoop.
	s.conn.SetPingHandler(func(data string) error {
		extend()
		err := s.conn.WriteControl(websocket.PongMessage, []byte(data), time.Now().Add(writeWait))
		if errors.Is(err, websocket.ErrCloseSent) {
			return nil
		}
		return err
	})

	for {
		typ, data, err := s.conn.ReadMessage()
		if err != nil {
			s.logReadError(err)
			return
		}
		extend()
		if typ != websocket.TextMessage {
			s.send(protocol.Error("", protocol.CodeBadRequest, "expected text message"))
			continue
		}
		s.handle(data)
	}
}

func (s *Session) logReadError(err error) {
	switch {
	case s.ctx.Err() != nil:
		// Соединение закрыл writeLoop или сервер — причина уже известна.
	case websocket.IsCloseError(err, websocket.CloseNormalClosure, websocket.CloseGoingAway, websocket.CloseNoStatusReceived):
		s.log.Debug("ws closed by client", "err", err)
	default:
		s.log.Info("ws read failed", "err", err)
	}
}

func (s *Session) writeLoop() {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		s.cancel()         // ошибка записи тоже закрывает сессию
		_ = s.conn.Close() // разблокирует ReadMessage в readLoop
	}()

	for {
		select {
		case <-s.ctx.Done():
			// Close-фрейм: клиент поймёт, что сервер закрыл соединение сам,
			// а не оборвалась сеть. Если клиент уже ушёл, ошибку игнорируем.
			_ = s.conn.WriteControl(websocket.CloseMessage,
				websocket.FormatCloseMessage(websocket.CloseGoingAway, ""),
				time.Now().Add(writeWait))
			return
		case m := <-s.out:
			_ = s.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := s.writeJSON(m); err != nil {
				s.log.Info("ws write failed", "err", err)
				return
			}
		case <-ticker.C:
			if err := s.conn.WriteControl(websocket.PingMessage, nil, time.Now().Add(writeWait)); err != nil {
				s.log.Info("ws ping failed", "err", err)
				return
			}
		}
	}
}

// writeJSON — как conn.WriteJSON, но без HTML-экранирования: иначе каждый
// «>», «<» и «&» в markdown-ответе уходит как > и т. п.
func (s *Session) writeJSON(m protocol.ServerMsg) error {
	w, err := s.conn.NextWriter(websocket.TextMessage)
	if err != nil {
		return err
	}
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(m); err != nil {
		_ = w.Close()
		return err
	}
	return w.Close()
}

func (s *Session) handle(data []byte) {
	var m protocol.ClientMsg
	if err := json.Unmarshal(data, &m); err != nil {
		s.send(protocol.Error("", protocol.CodeBadRequest, "invalid json"))
		return
	}
	if m.ID == "" || len(m.ID) > maxIDLen {
		s.send(protocol.Error("", protocol.CodeBadRequest, "id is required (max 128 chars)"))
		return
	}

	switch m.Type {
	case protocol.TypeUserMessage:
		s.startGeneration(m)
	case protocol.TypeCancel:
		if m.Keep != nil && *m.Keep < 0 {
			s.send(protocol.Error(m.ID, protocol.CodeBadRequest, "keep must not be negative"))
			return
		}
		s.cancelGeneration(m.ID, m.Keep)
	default:
		s.send(protocol.Error(m.ID, protocol.CodeBadRequest, "unknown type"))
	}
}

func (s *Session) startGeneration(m protocol.ClientMsg) {
	text := strings.TrimSpace(m.Text)
	switch {
	case text == "":
		s.send(protocol.Error(m.ID, protocol.CodeBadRequest, "text is empty"))
		return
	case len(m.ChatID) > maxIDLen:
		s.send(protocol.Error(m.ID, protocol.CodeBadRequest, "chat_id is too long"))
		return
	}

	s.mu.Lock()
	if s.active != nil {
		s.mu.Unlock()
		s.send(protocol.Error(m.ID, protocol.CodeBusy, "another response is being generated"))
		return
	}
	ctx, cancel := context.WithCancelCause(s.ctx)
	g := &generation{id: m.ID, cancel: cancel}
	s.active = g
	s.gens.Add(1)
	s.mu.Unlock()

	go func() {
		defer s.gens.Done()
		defer cancel(nil)

		final := s.generate(ctx, m.ID, m.ChatID, text)

		// active снимаем до отправки финального сообщения: получив done,
		// клиент сразу может прислать следующий вопрос и не должен получить busy.
		// keep читаем там же: cancel, пришедший позже, обрежет ответ сам.
		s.mu.Lock()
		if s.active == g {
			s.active = nil
		}
		keep := g.keep
		s.mu.Unlock()

		// Ответ уже сохранён: обрезаем его до того, что видел пользователь.
		// Это и cancel, пришедший, пока ответ сохранялся, и ответ, дошедший
		// до конца раньше отмены.
		if keep != nil && s.cutAnswer(m.ID, *keep) && final.Type == protocol.TypeDone {
			final = protocol.Done(m.ID, protocol.ReasonCancelled)
		}

		if final.Type != "" {
			s.send(final)
		}
	}()
}

// cancelGeneration отменяет генерацию запроса id. keep — сколько символов
// ответа видел пользователь: сохранённый ответ обрезается до них.
//
// Генерация может уже закончиться, пока ответ допечатывается у клиента.
// Тогда отменять нечего, но ответ с keep всё равно обрезается — синхронно,
// до следующей команды: следующий вопрос уйдёт в модель уже с обрезанным
// ответом. Отмена идемпотентна: повторная или чужая ничего не делает.
func (s *Session) cancelGeneration(id string, keep *int) {
	s.mu.Lock()
	if g := s.active; g != nil && g.id == id {
		if keep != nil {
			g.keep = keep
		}
		g.cancel(errCancelledByClient)
		s.mu.Unlock()
		return
	}
	s.mu.Unlock()

	if keep != nil {
		s.cutAnswer(id, *keep)
	}
}

// generate отвечает на запрос id: создаёт чат (если chatID пуст), сохраняет ход,
// стримит ответ модели и сохраняет итог по правилам статусов из плана.
// Возвращает финальное сообщение клиенту (done или error); пустое — слать нечего.
func (s *Session) generate(ctx context.Context, id, chatID, text string) protocol.ServerMsg {
	log := s.log.With("request_id", id)

	if chatID == "" {
		c, err := s.createChat(text)
		if err != nil {
			log.Error("create chat", "err", err)
			return protocol.Error(id, protocol.CodeInternal, "internal error")
		}
		chatID = c.ID
		s.send(protocol.ChatCreated(id, c.ID, c.Title))
	}
	log = log.With("chat_id", chatID)

	assistantID, err := s.beginTurn(chatID, id, text)
	switch {
	case errors.Is(err, store.ErrNotFound):
		return protocol.Error(id, protocol.CodeNotFound, "chat not found")
	case errors.Is(err, store.ErrDuplicateID):
		return protocol.Error(id, protocol.CodeBadRequest, "duplicate id")
	case err != nil:
		log.Error("begin turn", "err", err)
		return protocol.Error(id, protocol.CodeInternal, "internal error")
	}
	log = log.With("message_id", assistantID)
	s.send(protocol.Start(id, chatID, assistantID))

	history, err := s.history(chatID)
	if err != nil {
		log.Error("load history", "err", err)
		s.deleteTurn(log, id, assistantID)
		return protocol.Error(id, protocol.CodeInternal, "internal error")
	}

	started := time.Now()
	var answer strings.Builder
	err = s.provider.Stream(ctx, history, func(delta string) {
		if delta == "" {
			return
		}
		answer.WriteString(delta)
		s.send(protocol.Token(id, delta))
	})
	log = log.With("bytes", answer.Len(), "duration", time.Since(started).Round(time.Millisecond))

	// Порядок проверок важен: ответ, дошедший до конца, — complete,
	// даже если cancel пришёл в последний момент.
	switch {
	case err == nil:
		s.finishMessage(log, assistantID, answer.String(), store.StatusComplete)
		log.Info("generation complete")
		return protocol.Done(id, protocol.ReasonComplete)

	case ctx.Err() != nil:
		if context.Cause(ctx) == errCancelledByClient {
			s.finishMessage(log, assistantID, answer.String(), store.StatusCancelled)
			log.Info("generation cancelled")
			return protocol.Done(id, protocol.ReasonCancelled)
		}
		// Сессия закрыта: клиент отвалился или сервер останавливается.
		// Сообщать некому, частичный ответ остаётся в истории.
		s.finishMessage(log, assistantID, answer.String(), store.StatusInterrupted)
		log.Info("generation interrupted")
		return protocol.ServerMsg{}

	case answer.Len() == 0:
		// Ошибка до первого токена: вопрос не попадает в историю,
		// клиент покажет «Повторить». Созданный под запрос чат остаётся:
		// клиент уже знает его chat_id и повторит запрос в него.
		log.Warn("generation failed before first token", "err", err)
		s.deleteTurn(log, id, assistantID)
		return providerError(id, err)

	default:
		s.finishMessage(log, assistantID, answer.String(), store.StatusError)
		log.Warn("generation failed", "err", err)
		return providerError(id, err)
	}
}

func providerError(id string, err error) protocol.ServerMsg {
	if errors.Is(err, llm.ErrRateLimited) {
		return protocol.Error(id, protocol.CodeRateLimited, "rate limited")
	}
	return protocol.Error(id, protocol.CodeProviderError, "provider error")
}

// dbCtx — контекст для операций с БД. Не зависит от отмены генерации и сессии:
// отменённый ctx сорвал бы сохранение частичного ответа. Таймаут не даёт зависнуть.
func (s *Session) dbCtx() (context.Context, context.CancelFunc) {
	return context.WithTimeout(context.WithoutCancel(s.ctx), dbTimeout)
}

func (s *Session) createChat(text string) (store.Chat, error) {
	ctx, cancel := s.dbCtx()
	defer cancel()
	return s.store.CreateChat(ctx, s.clientID, store.Title(text))
}

func (s *Session) beginTurn(chatID, userMsgID, text string) (string, error) {
	ctx, cancel := s.dbCtx()
	defer cancel()
	return s.store.BeginTurn(ctx, s.clientID, chatID, userMsgID, text)
}

// history возвращает контекст для модели. Текущий вопрос уже сохранён
// BeginTurn и попадает в историю последним; пустой ответ-заготовка — нет.
func (s *Session) history(chatID string) ([]llm.Message, error) {
	ctx, cancel := s.dbCtx()
	defer cancel()
	msgs, err := s.store.History(ctx, chatID, historyLimit)
	if err != nil {
		return nil, err
	}
	out := make([]llm.Message, len(msgs))
	for i, m := range msgs {
		out[i] = llm.Message{Role: m.Role, Text: m.Content}
	}
	return out, nil
}

// finishMessage сохраняет итог ответа. Ошибку только логирует: клиент текст
// уже получил, а сообщение, оставшееся в streaming, исправит следующий старт сервера.
func (s *Session) finishMessage(log *slog.Logger, id, content, status string) {
	ctx, cancel := s.dbCtx()
	defer cancel()
	if err := s.store.FinishMessage(ctx, id, content, status); err != nil {
		log.Error("save answer", "status", status, "err", err)
	}
}

// cutAnswer обрезает ответ на запрос id до keep символов. Ошибку только
// логирует: у клиента ответ уже обрезан, в БД останется полный текст.
func (s *Session) cutAnswer(id string, keep int) bool {
	ctx, cancel := s.dbCtx()
	defer cancel()
	cut, err := s.store.CutAnswer(ctx, s.clientID, id, keep)
	if err != nil {
		s.log.Error("cut answer", "request_id", id, "err", err)
		return false
	}
	if cut {
		s.log.Info("answer cut to what the client showed", "request_id", id, "keep", keep)
	}
	return cut
}

func (s *Session) deleteTurn(log *slog.Logger, userMsgID, assistantMsgID string) {
	ctx, cancel := s.dbCtx()
	defer cancel()
	if err := s.store.DeleteTurn(ctx, userMsgID, assistantMsgID); err != nil {
		log.Error("delete turn", "err", err)
	}
}
