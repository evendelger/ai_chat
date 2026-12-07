// Package protocol описывает JSON-сообщения WebSocket /ws.
// Таблицы типов и полей — в server/README.md, раздел «WebSocket /ws».
package protocol

// Типы сообщений клиент → сервер.
const (
	TypeUserMessage = "user_message"
	TypeCancel      = "cancel"
)

// Типы сообщений сервер → клиент.
const (
	TypeReady       = "ready"
	TypeChatCreated = "chat_created"
	TypeStart       = "start"
	TypeToken       = "token"
	TypeDone        = "done"
	TypeError       = "error"
)

// Причины завершения в done.
const (
	ReasonComplete  = "complete"
	ReasonCancelled = "cancelled"
)

// ErrorCode — код в сообщении error. Клиент показывает текст по коду,
// message нужен только для отладки.
type ErrorCode string

const (
	CodeBadRequest    ErrorCode = "bad_request"
	CodeUnauthorized  ErrorCode = "unauthorized"
	CodeNotFound      ErrorCode = "not_found"
	CodeBusy          ErrorCode = "busy"
	CodeRateLimited   ErrorCode = "rate_limited"
	CodeProviderError ErrorCode = "provider_error"
	CodeInternal      ErrorCode = "internal"
)

// ClientMsg — сообщение от клиента. Какие поля заполнены, зависит от Type.
type ClientMsg struct {
	Type   string `json:"type"`
	ID     string `json:"id"`
	ChatID string `json:"chat_id,omitempty"`
	Text   string `json:"text,omitempty"`
	// Keep — в cancel: сколько символов (рун) ответа клиент успел показать.
	// Ответ сохраняется обрезанным до них. nil — сохранить всё, что пришло от модели.
	Keep *int `json:"keep,omitempty"`
}

// ServerMsg — сообщение клиенту. Собирается конструкторами ниже:
// они заполняют ровно те поля, которые есть у типа в протоколе.
// Пустые поля не попадают в JSON (omitempty), поэтому конструкторы
// не принимают пустых значений там, где поле обязательно.
type ServerMsg struct {
	Type      string    `json:"type"`
	ID        string    `json:"id,omitempty"`
	ChatID    string    `json:"chat_id,omitempty"`
	MessageID string    `json:"message_id,omitempty"`
	Title     string    `json:"title,omitempty"`
	Delta     string    `json:"delta,omitempty"`
	Reason    string    `json:"reason,omitempty"`
	Model     string    `json:"model,omitempty"`
	Code      ErrorCode `json:"code,omitempty"`
	Message   string    `json:"message,omitempty"`
}

// Ready — соединение готово, model — имя модели провайдера.
func Ready(model string) ServerMsg { return ServerMsg{Type: TypeReady, Model: model} }

// ChatCreated — под запрос id создан новый чат.
func ChatCreated(id, chatID, title string) ServerMsg {
	return ServerMsg{Type: TypeChatCreated, ID: id, ChatID: chatID, Title: title}
}

// Start — модель начала отвечать, messageID — id ассистентского сообщения в БД.
func Start(id, chatID, messageID string) ServerMsg {
	return ServerMsg{Type: TypeStart, ID: id, ChatID: chatID, MessageID: messageID}
}

// Token — очередной кусок ответа. delta не пустая: пустые куски сессия не шлёт.
func Token(id, delta string) ServerMsg { return ServerMsg{Type: TypeToken, ID: id, Delta: delta} }

// Done — ответ закончен, reason — ReasonComplete или ReasonCancelled.
func Done(id, reason string) ServerMsg { return ServerMsg{Type: TypeDone, ID: id, Reason: reason} }

// Error — ошибка. id пустой, если ошибка не относится к запросу (например, битый JSON).
func Error(id string, code ErrorCode, message string) ServerMsg {
	return ServerMsg{Type: TypeError, ID: id, Code: code, Message: message}
}
