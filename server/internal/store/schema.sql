CREATE TABLE IF NOT EXISTS chats (
  id          TEXT PRIMARY KEY,
  client_id   TEXT NOT NULL,
  title       TEXT NOT NULL,
  created_at  INTEGER NOT NULL,      -- unix ms
  updated_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS chats_client_updated ON chats(client_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS messages (
  id          TEXT PRIMARY KEY,
  chat_id     TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
  role        TEXT NOT NULL,         -- user | assistant
  content     TEXT NOT NULL,
  status      TEXT NOT NULL,         -- complete | streaming | cancelled | interrupted | error
  created_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS messages_chat_created ON messages(chat_id, created_at);
