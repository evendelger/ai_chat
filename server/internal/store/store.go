// Package store хранит чаты и сообщения в SQLite.
package store

import (
	"context"
	"database/sql"
	_ "embed"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"modernc.org/sqlite"
	sqlite3 "modernc.org/sqlite/lib"
)

//go:embed schema.sql
var schema string

// Роли сообщений.
const (
	RoleUser      = "user"
	RoleAssistant = "assistant"
)

// Статусы сообщений. Правила переходов — в server/README.md, «Статусы сообщений».
const (
	StatusComplete    = "complete"
	StatusStreaming   = "streaming"
	StatusCancelled   = "cancelled"
	StatusInterrupted = "interrupted"
	StatusError       = "error"
)

// TitleMaxRunes — длина заголовка чата в рунах.
const TitleMaxRunes = 40

var (
	// ErrNotFound — чата или сообщения нет, либо чат принадлежит другому клиенту.
	ErrNotFound = errors.New("not found")
	// ErrDuplicateID — сообщение с таким id уже есть (клиент повторил id запроса).
	ErrDuplicateID = errors.New("duplicate id")
)

// Chat — чат в списке.
type Chat struct {
	ID        string
	Title     string
	CreatedAt time.Time
	UpdatedAt time.Time
}

// Message — сообщение чата.
type Message struct {
	ID        string
	Role      string // RoleUser | RoleAssistant
	Content   string
	Status    string
	CreatedAt time.Time
}

// Store — хранилище поверх database/sql.
type Store struct {
	db  *sql.DB
	now func() time.Time // подменяется в тестах
}

// Open открывает (или создаёт) базу по пути path и применяет схему.
// path == ":memory:" — база в памяти, для тестов.
func Open(ctx context.Context, path string) (*Store, error) {
	// Прагмы задаются в DSN, а не через Exec: драйвер выполняет их на каждом
	// новом соединении пула. foreign_keys действует только на соединение,
	// и без этого ON DELETE CASCADE сработал бы через раз.
	// _txlock=immediate берёт блокировку записи в начале транзакции:
	// в WAL это убирает SQLITE_BUSY при попытке повысить блокировку посреди tx.
	dsn := path + "?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_pragma=foreign_keys(1)&_txlock=immediate"
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	if path == ":memory:" {
		// Каждое соединение с :memory: — своя пустая база. Одно соединение — одна база.
		db.SetMaxOpenConns(1)
	}

	if _, err := db.ExecContext(ctx, schema); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("apply schema: %w", err)
	}
	return &Store{db: db, now: time.Now}, nil
}

// Close закрывает базу.
func (s *Store) Close() error { return s.db.Close() }

// ListChats возвращает чаты клиента, свежие сверху.
func (s *Store) ListChats(ctx context.Context, clientID string) ([]Chat, error) {
	rows, err := s.db.QueryContext(ctx, `
		SELECT id, title, created_at, updated_at FROM chats
		WHERE client_id = ?
		ORDER BY updated_at DESC, rowid DESC`, clientID)
	if err != nil {
		return nil, fmt.Errorf("list chats: %w", err)
	}
	defer rows.Close()

	chats := []Chat{}
	for rows.Next() {
		var c Chat
		var created, updated int64
		if err := rows.Scan(&c.ID, &c.Title, &created, &updated); err != nil {
			return nil, fmt.Errorf("list chats: %w", err)
		}
		c.CreatedAt, c.UpdatedAt = time.UnixMilli(created), time.UnixMilli(updated)
		chats = append(chats, c)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("list chats: %w", err)
	}
	return chats, nil
}

// CreateChat создаёт пустой чат клиента с заголовком title.
func (s *Store) CreateChat(ctx context.Context, clientID, title string) (Chat, error) {
	ms := s.now().UnixMilli()
	// Время с точностью БД, чтобы совпадало с прочитанным позже.
	t := time.UnixMilli(ms)
	c := Chat{ID: uuid.NewString(), Title: title, CreatedAt: t, UpdatedAt: t}
	_, err := s.db.ExecContext(ctx, `
		INSERT INTO chats (id, client_id, title, created_at, updated_at)
		VALUES (?, ?, ?, ?, ?)`,
		c.ID, clientID, c.Title, ms, ms)
	if err != nil {
		return Chat{}, fmt.Errorf("create chat: %w", err)
	}
	return c, nil
}

// DeleteChat удаляет чат клиента вместе с сообщениями.
func (s *Store) DeleteChat(ctx context.Context, clientID, chatID string) error {
	res, err := s.db.ExecContext(ctx,
		`DELETE FROM chats WHERE id = ? AND client_id = ?`, chatID, clientID)
	if err != nil {
		return fmt.Errorf("delete chat: %w", err)
	}
	return requireAffected(res, "delete chat")
}

// GetMessages возвращает все сообщения чата клиента по порядку.
func (s *Store) GetMessages(ctx context.Context, clientID, chatID string) ([]Message, error) {
	if err := s.checkOwner(ctx, clientID, chatID); err != nil {
		return nil, fmt.Errorf("get messages: %w", err)
	}
	// rowid — второй ключ сортировки: user- и assistant-сообщение одного хода
	// вставляются в одной транзакции и часто получают одинаковый created_at.
	rows, err := s.db.QueryContext(ctx, `
		SELECT id, role, content, status, created_at FROM messages
		WHERE chat_id = ?
		ORDER BY created_at, rowid`, chatID)
	if err != nil {
		return nil, fmt.Errorf("get messages: %w", err)
	}
	msgs, err := scanMessages(rows)
	if err != nil {
		return nil, fmt.Errorf("get messages: %w", err)
	}
	return msgs, nil
}

// BeginTurn начинает ход в чате клиента: в одной транзакции сохраняет
// user-сообщение с id userMsgID (status complete) и пустое ассистентское
// (status streaming), поднимает чат наверх списка.
// Возвращает id ассистентского сообщения.
func (s *Store) BeginTurn(ctx context.Context, clientID, chatID, userMsgID, text string) (string, error) {
	assistantID := uuid.NewString()
	now := s.now().UnixMilli()

	err := s.inTx(ctx, func(tx *sql.Tx) error {
		res, err := tx.ExecContext(ctx,
			`UPDATE chats SET updated_at = ? WHERE id = ? AND client_id = ?`, now, chatID, clientID)
		if err != nil {
			return err
		}
		if err := requireAffected(res, "touch chat"); err != nil {
			return err
		}
		_, err = tx.ExecContext(ctx, `
			INSERT INTO messages (id, chat_id, role, content, status, created_at)
			VALUES (?, ?, ?, ?, ?, ?), (?, ?, ?, '', ?, ?)`,
			userMsgID, chatID, RoleUser, text, StatusComplete, now,
			assistantID, chatID, RoleAssistant, StatusStreaming, now)
		if isPrimaryKeyViolation(err) {
			return ErrDuplicateID
		}
		return err
	})
	if err != nil {
		return "", fmt.Errorf("begin turn: %w", err)
	}
	return assistantID, nil
}

// FinishMessage записывает итоговый текст и статус ассистентского сообщения.
func (s *Store) FinishMessage(ctx context.Context, id, content, status string) error {
	res, err := s.db.ExecContext(ctx,
		`UPDATE messages SET content = ?, status = ? WHERE id = ?`, content, status, id)
	if err != nil {
		return fmt.Errorf("finish message: %w", err)
	}
	return requireAffected(res, "finish message")
}

// CutAnswer обрезает ответ на вопрос userMsgID клиента до первых keep символов
// (рун) и ставит ему статус cancelled: пользователь остановил ответ, пока тот
// допечатывался, и остального не видел. Ответ меняется, только если генерация
// его закончена и ход последний в чате: на полный текст более раннего ответа
// уже могли опираться следующие. Возвращает true, если ответ обрезан;
// false — если ответа нет, он не подходит или короче keep.
func (s *Store) CutAnswer(ctx context.Context, clientID, userMsgID string, keep int) (bool, error) {
	cut := false
	err := s.inTx(ctx, func(tx *sql.Tx) error {
		// a — сообщение сразу после вопроса u и последнее в чате.
		var id, content string
		err := tx.QueryRowContext(ctx, `
			SELECT a.id, a.content FROM messages u
			JOIN chats c ON c.id = u.chat_id
			JOIN messages a ON a.chat_id = u.chat_id AND a.rowid > u.rowid
			WHERE u.id = ? AND u.role = ? AND c.client_id = ?
			  AND a.role = ? AND a.status <> ?
			  AND NOT EXISTS (SELECT 1 FROM messages b
			    WHERE b.chat_id = u.chat_id AND b.rowid > u.rowid AND b.rowid <> a.rowid)`,
			userMsgID, RoleUser, clientID, RoleAssistant, StatusStreaming).Scan(&id, &content)
		if errors.Is(err, sql.ErrNoRows) {
			return nil
		}
		if err != nil {
			return err
		}

		prefix := prefixRunes(content, keep)
		if len(prefix) == len(content) {
			return nil
		}
		if _, err := tx.ExecContext(ctx,
			`UPDATE messages SET content = ?, status = ? WHERE id = ?`,
			prefix, StatusCancelled, id); err != nil {
			return err
		}
		cut = true
		return nil
	})
	if err != nil {
		return false, fmt.Errorf("cut answer: %w", err)
	}
	return cut, nil
}

// prefixRunes — первые n рун s. Режет по границе руны и не перекодирует байты.
func prefixRunes(s string, n int) string {
	if n <= 0 {
		return ""
	}
	i := 0
	for pos := range s {
		if i == n {
			return s[:pos]
		}
		i++
	}
	return s
}

// DeleteTurn удаляет пару сообщений хода (ошибка провайдера до первого токена).
// Чат остаётся, даже если в нём больше нет сообщений.
func (s *Store) DeleteTurn(ctx context.Context, userMsgID, assistantMsgID string) error {
	_, err := s.db.ExecContext(ctx,
		`DELETE FROM messages WHERE id IN (?, ?)`, userMsgID, assistantMsgID)
	if err != nil {
		return fmt.Errorf("delete turn: %w", err)
	}
	return nil
}

// History возвращает последние limit сообщений чата с непустым текстом,
// от старых к новым, — контекст для LLM.
func (s *Store) History(ctx context.Context, chatID string, limit int) ([]Message, error) {
	rows, err := s.db.QueryContext(ctx, `
		SELECT id, role, content, status, created_at FROM (
			SELECT id, role, content, status, created_at, rowid AS rid FROM messages
			WHERE chat_id = ? AND content <> ''
			ORDER BY created_at DESC, rowid DESC
			LIMIT ?
		) ORDER BY created_at, rid`, chatID, limit)
	if err != nil {
		return nil, fmt.Errorf("history: %w", err)
	}
	msgs, err := scanMessages(rows)
	if err != nil {
		return nil, fmt.Errorf("history: %w", err)
	}
	return msgs, nil
}

// MarkStreamingInterrupted переводит сообщения, оставшиеся в streaming после
// падения сервера, в interrupted. Вызывается при старте. Возвращает их число.
func (s *Store) MarkStreamingInterrupted(ctx context.Context) (int64, error) {
	res, err := s.db.ExecContext(ctx,
		`UPDATE messages SET status = ? WHERE status = ?`, StatusInterrupted, StatusStreaming)
	if err != nil {
		return 0, fmt.Errorf("mark interrupted: %w", err)
	}
	return res.RowsAffected()
}

// Title делает заголовок чата из первого сообщения: пробелы и переводы строк
// схлопываются, текст обрезается до TitleMaxRunes рун. Обрезка по байтам
// разрезала бы кириллическую букву пополам.
func Title(text string) string {
	t := strings.Join(strings.Fields(text), " ")
	if r := []rune(t); len(r) > TitleMaxRunes {
		t = strings.TrimSpace(string(r[:TitleMaxRunes]))
	}
	return t
}

func (s *Store) checkOwner(ctx context.Context, clientID, chatID string) error {
	var one int
	err := s.db.QueryRowContext(ctx,
		`SELECT 1 FROM chats WHERE id = ? AND client_id = ?`, chatID, clientID).Scan(&one)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrNotFound
	}
	return err
}

func (s *Store) inTx(ctx context.Context, fn func(*sql.Tx) error) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	if err := fn(tx); err != nil {
		_ = tx.Rollback()
		return err
	}
	return tx.Commit()
}

func scanMessages(rows *sql.Rows) ([]Message, error) {
	defer rows.Close()
	msgs := []Message{}
	for rows.Next() {
		var m Message
		var created int64
		if err := rows.Scan(&m.ID, &m.Role, &m.Content, &m.Status, &created); err != nil {
			return nil, err
		}
		m.CreatedAt = time.UnixMilli(created)
		msgs = append(msgs, m)
	}
	return msgs, rows.Err()
}

func requireAffected(res sql.Result, op string) error {
	n, err := res.RowsAffected()
	if err != nil {
		return fmt.Errorf("%s: %w", op, err)
	}
	if n == 0 {
		return fmt.Errorf("%s: %w", op, ErrNotFound)
	}
	return nil
}

func isPrimaryKeyViolation(err error) bool {
	var se *sqlite.Error
	return errors.As(err, &se) && se.Code() == sqlite3.SQLITE_CONSTRAINT_PRIMARYKEY
}
