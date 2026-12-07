package store

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

// newTestStore открывает базу в памяти с управляемыми часами:
// каждый вызов now сдвигает время на 1 мс, чтобы порядок был детерминирован.
func newTestStore(t *testing.T) *Store {
	t.Helper()
	s, err := Open(context.Background(), ":memory:")
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })

	clock := time.UnixMilli(1_700_000_000_000)
	s.now = func() time.Time {
		clock = clock.Add(time.Millisecond)
		return clock
	}
	return s
}

func mustCreateChat(t *testing.T, s *Store, clientID, title string) Chat {
	t.Helper()
	c, err := s.CreateChat(context.Background(), clientID, title)
	if err != nil {
		t.Fatalf("CreateChat: %v", err)
	}
	return c
}

func mustBeginTurn(t *testing.T, s *Store, clientID, chatID, userID, text string) string {
	t.Helper()
	id, err := s.BeginTurn(context.Background(), clientID, chatID, userID, text)
	if err != nil {
		t.Fatalf("BeginTurn: %v", err)
	}
	return id
}

func TestListChats_OwnClientNewestFirst(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()

	a := mustCreateChat(t, s, "client-1", "a")
	b := mustCreateChat(t, s, "client-1", "b")
	mustCreateChat(t, s, "client-2", "чужой")

	got, err := s.ListChats(ctx, "client-1")
	if err != nil {
		t.Fatalf("ListChats: %v", err)
	}
	if ids := chatIDs(got); !slices.Equal(ids, []string{b.ID, a.ID}) {
		t.Fatalf("order = %v, want [b a]", ids)
	}

	// Новый ход поднимает чат наверх.
	mustBeginTurn(t, s, "client-1", a.ID, "u1", "привет")
	got, _ = s.ListChats(ctx, "client-1")
	if ids := chatIDs(got); !slices.Equal(ids, []string{a.ID, b.ID}) {
		t.Fatalf("after turn order = %v, want [a b]", ids)
	}
	if !got[0].UpdatedAt.After(got[0].CreatedAt) {
		t.Errorf("updated_at not bumped: %v <= %v", got[0].UpdatedAt, got[0].CreatedAt)
	}
}

func TestListChats_EmptyIsNotNil(t *testing.T) {
	s := newTestStore(t)
	got, err := s.ListChats(context.Background(), "nobody")
	if err != nil {
		t.Fatalf("ListChats: %v", err)
	}
	// nil превратился бы в JSON null, клиенту нужен [].
	if got == nil || len(got) != 0 {
		t.Fatalf("got %#v, want empty non-nil slice", got)
	}
}

func TestBeginTurn_SavesPairAndKeepsOrder(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")

	a1 := mustBeginTurn(t, s, "client-1", c.ID, "u1", "первый")
	if err := s.FinishMessage(ctx, a1, "ответ 1", StatusComplete); err != nil {
		t.Fatalf("FinishMessage: %v", err)
	}
	a2 := mustBeginTurn(t, s, "client-1", c.ID, "u2", "второй")

	msgs, err := s.GetMessages(ctx, "client-1", c.ID)
	if err != nil {
		t.Fatalf("GetMessages: %v", err)
	}
	want := []Message{
		{ID: "u1", Role: RoleUser, Content: "первый", Status: StatusComplete},
		{ID: a1, Role: RoleAssistant, Content: "ответ 1", Status: StatusComplete},
		{ID: "u2", Role: RoleUser, Content: "второй", Status: StatusComplete},
		{ID: a2, Role: RoleAssistant, Content: "", Status: StatusStreaming},
	}
	if len(msgs) != len(want) {
		t.Fatalf("got %d messages, want %d: %+v", len(msgs), len(want), msgs)
	}
	for i := range want {
		m := msgs[i]
		m.CreatedAt = time.Time{}
		if m != want[i] {
			t.Errorf("msg[%d] = %+v, want %+v", i, m, want[i])
		}
	}
	// Пара одного хода вставлена с одинаковым created_at — порядок держит rowid.
	if !msgs[0].CreatedAt.Equal(msgs[1].CreatedAt) {
		t.Errorf("turn pair created_at differ: %v vs %v", msgs[0].CreatedAt, msgs[1].CreatedAt)
	}
}

func TestBeginTurn_Errors(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")
	mustBeginTurn(t, s, "client-1", c.ID, "u1", "hi")

	tests := []struct {
		name             string
		client, chat, id string
		want             error
	}{
		{"unknown chat", "client-1", "missing", "u2", ErrNotFound},
		{"foreign chat", "client-2", c.ID, "u2", ErrNotFound},
		{"duplicate user id", "client-1", c.ID, "u1", ErrDuplicateID},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := s.BeginTurn(ctx, tt.client, tt.chat, tt.id, "x")
			if !errors.Is(err, tt.want) {
				t.Fatalf("err = %v, want %v", err, tt.want)
			}
		})
	}

	// Неудачные попытки ничего не оставили.
	msgs, _ := s.GetMessages(ctx, "client-1", c.ID)
	if len(msgs) != 2 {
		t.Fatalf("got %d messages after failed turns, want 2", len(msgs))
	}
}

func TestFinishMessage_NotFound(t *testing.T) {
	s := newTestStore(t)
	err := s.FinishMessage(context.Background(), "missing", "x", StatusComplete)
	if !errors.Is(err, ErrNotFound) {
		t.Fatalf("err = %v, want ErrNotFound", err)
	}
}

func TestCutAnswer(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")
	a1 := mustBeginTurn(t, s, "client-1", c.ID, "u1", "первый")
	mustFinish(t, s, a1, "первый ответ", StatusComplete)
	a2 := mustBeginTurn(t, s, "client-1", c.ID, "u2", "второй")

	answer := func(id string) Message {
		t.Helper()
		msgs, err := s.GetMessages(ctx, "client-1", c.ID)
		if err != nil {
			t.Fatalf("GetMessages: %v", err)
		}
		for _, m := range msgs {
			if m.ID == id {
				return m
			}
		}
		t.Fatalf("message %s not found", id)
		return Message{}
	}
	cut := func(clientID, userMsgID string, keep int, want bool) {
		t.Helper()
		got, err := s.CutAnswer(ctx, clientID, userMsgID, keep)
		if err != nil || got != want {
			t.Fatalf("CutAnswer(%s, %s, %d) = %v, %v; want %v", clientID, userMsgID, keep, got, err, want)
		}
	}

	// Генерация ещё идёт: ответ пишет она.
	cut("client-1", "u2", 1, false)

	mustFinish(t, s, a2, "Ответ 👋 мир", StatusComplete)
	cut("client-2", "u2", 1, false)   // чужой клиент
	cut("client-1", a2, 1, false)     // id ответа, а не вопроса
	cut("client-1", "u1", 1, false)   // ход не последний
	cut("client-1", "u2", 100, false) // ответ короче keep
	if m := answer(a2); m.Content != "Ответ 👋 мир" || m.Status != StatusComplete {
		t.Fatalf("answer changed without a cut: %+v", m)
	}

	// keep — в рунах: эмодзи — одна руна, кириллица не режется посередине.
	cut("client-1", "u2", 7, true)
	if m := answer(a2); m.Content != "Ответ 👋" || m.Status != StatusCancelled {
		t.Fatalf("answer = %q %s, want %q cancelled", m.Content, m.Status, "Ответ 👋")
	}
	cut("client-1", "u2", 0, true)
	if m := answer(a2); m.Content != "" || m.Status != StatusCancelled {
		t.Fatalf("answer = %q %s, want empty cancelled", m.Content, m.Status)
	}
	if m := answer(a1); m.Content != "первый ответ" || m.Status != StatusComplete {
		t.Fatalf("earlier answer changed: %+v", m)
	}
}

func mustFinish(t *testing.T, s *Store, id, content, status string) {
	t.Helper()
	if err := s.FinishMessage(context.Background(), id, content, status); err != nil {
		t.Fatalf("FinishMessage: %v", err)
	}
}

func TestDeleteTurn_KeepsChatAndOtherMessages(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")
	a1 := mustBeginTurn(t, s, "client-1", c.ID, "u1", "первый")
	a2 := mustBeginTurn(t, s, "client-1", c.ID, "u2", "второй")

	if err := s.DeleteTurn(ctx, "u2", a2); err != nil {
		t.Fatalf("DeleteTurn: %v", err)
	}
	msgs, err := s.GetMessages(ctx, "client-1", c.ID)
	if err != nil {
		t.Fatalf("GetMessages: %v", err)
	}
	if ids := messageIDs(msgs); !slices.Equal(ids, []string{"u1", a1}) {
		t.Fatalf("messages = %v, want [u1 %s]", ids, a1)
	}

	// Удаление единственного хода оставляет пустой чат.
	if err := s.DeleteTurn(ctx, "u1", a1); err != nil {
		t.Fatalf("DeleteTurn: %v", err)
	}
	if msgs, err := s.GetMessages(ctx, "client-1", c.ID); err != nil || len(msgs) != 0 {
		t.Fatalf("GetMessages = %v, %v; want empty chat", msgs, err)
	}
}

func TestDeleteChat_CascadesAndChecksOwner(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")
	mustBeginTurn(t, s, "client-1", c.ID, "u1", "hi")

	if err := s.DeleteChat(ctx, "client-2", c.ID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("foreign delete err = %v, want ErrNotFound", err)
	}
	if err := s.DeleteChat(ctx, "client-1", c.ID); err != nil {
		t.Fatalf("DeleteChat: %v", err)
	}
	if err := s.DeleteChat(ctx, "client-1", c.ID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("second delete err = %v, want ErrNotFound", err)
	}

	// Сообщения ушли каскадом (foreign_keys включены).
	var n int
	if err := s.db.QueryRow(`SELECT count(*) FROM messages`).Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != 0 {
		t.Fatalf("%d messages left after chat delete, want 0", n)
	}
}

func TestGetMessages_NotFound(t *testing.T) {
	s := newTestStore(t)
	c := mustCreateChat(t, s, "client-1", "t")

	for _, tt := range []struct{ client, chat string }{
		{"client-1", "missing"},
		{"client-2", c.ID},
	} {
		if _, err := s.GetMessages(context.Background(), tt.client, tt.chat); !errors.Is(err, ErrNotFound) {
			t.Errorf("GetMessages(%s, %s) err = %v, want ErrNotFound", tt.client, tt.chat, err)
		}
	}
}

func TestHistory_LastNonEmptyInOrder(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")

	a1 := mustBeginTurn(t, s, "client-1", c.ID, "u1", "q1")
	_ = s.FinishMessage(ctx, a1, "r1", StatusComplete)
	a2 := mustBeginTurn(t, s, "client-1", c.ID, "u2", "q2")
	_ = s.FinishMessage(ctx, a2, "", StatusCancelled) // отменён до первого токена
	mustBeginTurn(t, s, "client-1", c.ID, "u3", "q3") // идёт генерация

	got, err := s.History(ctx, c.ID, 30)
	if err != nil {
		t.Fatalf("History: %v", err)
	}
	if texts := contents(got); !slices.Equal(texts, []string{"q1", "r1", "q2", "q3"}) {
		t.Fatalf("history = %v, want [q1 r1 q2 q3]", texts)
	}

	got, _ = s.History(ctx, c.ID, 2)
	if texts := contents(got); !slices.Equal(texts, []string{"q2", "q3"}) {
		t.Fatalf("limited history = %v, want [q2 q3]", texts)
	}
}

func TestMarkStreamingInterrupted(t *testing.T) {
	s := newTestStore(t)
	ctx := context.Background()
	c := mustCreateChat(t, s, "client-1", "t")
	a1 := mustBeginTurn(t, s, "client-1", c.ID, "u1", "q1")
	_ = s.FinishMessage(ctx, a1, "r1", StatusComplete)
	a2 := mustBeginTurn(t, s, "client-1", c.ID, "u2", "q2")

	n, err := s.MarkStreamingInterrupted(ctx)
	if err != nil {
		t.Fatalf("MarkStreamingInterrupted: %v", err)
	}
	if n != 1 {
		t.Fatalf("marked %d, want 1", n)
	}
	msgs, _ := s.GetMessages(ctx, "client-1", c.ID)
	for _, m := range msgs {
		want := StatusComplete
		if m.ID == a2 {
			want = StatusInterrupted
		}
		if m.Status != want {
			t.Errorf("%s status = %s, want %s", m.ID, m.Status, want)
		}
	}
}

func TestOpen_FileReopenAndWAL(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "test.db")

	s, err := Open(ctx, path)
	if err != nil {
		t.Fatalf("Open: %v", err)
	}
	c := mustCreateChat(t, s, "client-1", "сохранится")
	var mode string
	if err := s.db.QueryRow(`PRAGMA journal_mode`).Scan(&mode); err != nil {
		t.Fatal(err)
	}
	if mode != "wal" {
		t.Errorf("journal_mode = %q, want wal", mode)
	}
	_ = s.Close()

	// Повторное открытие: схема IF NOT EXISTS не падает, данные на месте.
	s, err = Open(ctx, path)
	if err != nil {
		t.Fatalf("reopen: %v", err)
	}
	defer s.Close()
	chats, err := s.ListChats(ctx, "client-1")
	if err != nil || len(chats) != 1 || chats[0].ID != c.ID {
		t.Fatalf("after reopen ListChats = %+v, %v", chats, err)
	}
}

func TestTitle(t *testing.T) {
	long := strings.Repeat("я", 50)
	tests := []struct{ in, want string }{
		{"Привет", "Привет"},
		{"  много   пробелов\nи\tстрок  ", "много пробелов и строк"},
		{long, strings.Repeat("я", TitleMaxRunes)},
		{strings.Repeat("а", 39) + " хвост", strings.Repeat("а", 39)}, // пробел на границе обрезается
	}
	for _, tt := range tests {
		if got := Title(tt.in); got != tt.want {
			t.Errorf("Title(%q) = %q, want %q", tt.in, got, tt.want)
		}
	}
}

func chatIDs(cs []Chat) []string {
	ids := make([]string, len(cs))
	for i, c := range cs {
		ids[i] = c.ID
	}
	return ids
}

func messageIDs(ms []Message) []string {
	ids := make([]string, len(ms))
	for i, m := range ms {
		ids[i] = m.ID
	}
	return ids
}

func contents(ms []Message) []string {
	out := make([]string, len(ms))
	for i, m := range ms {
		out[i] = m.Content
	}
	return out
}
