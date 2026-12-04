# AI Chat — сервер

Go-сервер чата: принимает вопросы по WebSocket, стримит ответ LLM
токен за токеном, хранит чаты и историю в SQLite. Список чатов и историю
отдаёт по REST.

Зависимостей три: `gorilla/websocket`, `modernc.org/sqlite` (чистый Go,
без cgo) и `google/uuid`. Роутинг, HTTP-клиент к Gemini, логи и тесты
сделаны на стандартной библиотеке.

## Запуск

Нужен Go 1.27+.

```sh
cp .env.example .env   # .env в .gitignore
make run               # подхватывает .env и запускает сервер
```

По умолчанию сервер слушает `:8080` и отвечает mock-провайдером:
заготовленным markdown-ответом с задержкой 30–80 мс между словами.
Mock не тратит лимиты Gemini и подходит для отладки UI.

Проверка:

```sh
curl localhost:8080/health
# ok

curl -H 'Authorization: Bearer dev' -H 'X-Client-Id: test' localhost:8080/api/chats
# {"success":true,"data":[]}

websocat -H 'Authorization: Bearer dev' -H 'X-Client-Id: test' ws://localhost:8080/ws
{"type":"user_message","id":"r1","text":"Привет"}
```

## Переменные окружения

| Переменная | По умолчанию | Описание |
|---|---|---|
| `ADDR` | `:8080` | Адрес сервера. `:8080`, а не `localhost:8080`, иначе телефон в локальной сети не подключится |
| `APP_TOKEN` | — | Общий Bearer-токен клиента. Обязателен |
| `DB_PATH` | `ai_chat.db` | Путь к файлу SQLite. Схема создаётся при старте |
| `PROVIDER` | `mock` | `mock` или `gemini` |
| `GEMINI_API_KEY` | — | Ключ из Google AI Studio. Обязателен при `PROVIDER=gemini` |
| `GEMINI_MODEL` | — | Имя модели, например flash-модель из AI Studio. Обязательна при `PROVIDER=gemini` |

Если конфиг невалиден, сервер не стартует и перечисляет все ошибки разом.

## Команды

```sh
make run           # запуск с .env
make test          # go test -race ./...
make vet           # go vet ./...
make build         # bin/ai-chat
make build-linux   # bin/ai-chat-linux-amd64, статический бинарник для VPS
make clean
```

## Устройство

```
cmd/server/main.go     конфиг, сборка зависимостей, graceful shutdown
internal/
  config/              env → Config, валидация
  protocol/            типы WebSocket-сообщений и коды ошибок
  httpapi/             REST-хендлеры, middleware авторизации, JSON-конверт
  ws/                  upgrade и запуск сессии, ожидание сессий при остановке
  chat/                Session: readLoop, writeLoop, generate
  llm/                 интерфейс Provider, Mock, Gemini (SSE без SDK)
  store/               chats и messages поверх database/sql, schema.sql через embed
```

## Авторизация

Все запросы, кроме `/health`, требуют двух заголовков:

```
Authorization: Bearer <APP_TOKEN>
X-Client-Id: <id клиента, до 128 символов>
```

Без верного токена сервер отвечает `401`, без `X-Client-Id` — `400`.
Для `/ws` проверка идёт до upgrade, поэтому ошибка приходит обычным
HTTP-ответом. Каждый клиент видит только свои чаты; чужой и несуществующий
чат неотличимы, оба дают `404`.

## REST

Ответы приходят в конверте, который понимает `ApiResponse<T>` из
`app/packages/client_api`:

```json
{"success": true, "data": ...}
{"success": false, "message": "chat not found"}
```

| Метод | Путь | `data` |
|---|---|---|
| GET | `/health` | `ok` текстом, без авторизации и конверта |
| GET | `/api/chats` | `[{id, title, updated_at}]`, свежие сверху |
| GET | `/api/chats/{id}/messages` | `[{id, role, content, status, created_at}]` |
| DELETE | `/api/chats/{id}` | — (сообщения удаляются каскадом) |

Время — unix ms. Отдельного эндпоинта для создания чата нет: чат появляется
с первым сообщением по WebSocket.

## WebSocket `/ws`

Одно соединение на приложение, сообщения — JSON в текстовых фреймах.
После подключения сервер шлёт `ready`.

**Клиент → сервер**

| type | Поля | Назначение |
|---|---|---|
| `user_message` | `id`, `chat_id?`, `text` | Вопрос. `id` — UUID от клиента, он же id запроса и user-сообщения. Без `chat_id` сервер создаёт новый чат |
| `cancel` | `id` | Остановить генерацию запроса `id`. Повторная или запоздалая отмена ничего не делает |

**Сервер → клиент**

| type | Поля | Назначение |
|---|---|---|
| `ready` | `model` | Соединение готово, `model` — имя модели |
| `chat_created` | `id`, `chat_id`, `title` | Под запрос `id` создан новый чат |
| `start` | `id`, `chat_id`, `message_id` | Модель начала отвечать, `message_id` — id ответа в БД |
| `token` | `id`, `delta` | Очередной кусок ответа, всегда непустой |
| `done` | `id`, `reason` | Ответ закончен: `complete` или `cancelled` |
| `error` | `id?`, `code`, `message` | Ошибка. `id` пуст, если она не относится к запросу (например, битый JSON) |

Коды ошибок: `bad_request`, `unauthorized`, `not_found`, `busy`,
`rate_limited`, `provider_error`, `internal`. Клиент показывает текст
по коду, `message` нужен для отладки.

Пример:

```
← {"type":"ready","model":"mock"}
→ {"type":"user_message","id":"r1","text":"Привет"}
← {"type":"chat_created","id":"r1","chat_id":"c1","title":"Привет"}
← {"type":"start","id":"r1","chat_id":"c1","message_id":"m2"}
← {"type":"token","id":"r1","delta":"Здрав"}
← {"type":"token","id":"r1","delta":"ствуйте!"}
← {"type":"done","id":"r1","reason":"complete"}
```

Ограничения:

- одна генерация на соединение: `user_message` во время ответа даёт `busy`;
- входящее сообщение — до 64 KB, `id` и `chat_id` — до 128 символов;
- в модель уходят последние 30 непустых сообщений чата;
- заголовок чата — первые 40 символов первого вопроса;
- сервер шлёт ping каждые 54 с и закрывает соединение, если от клиента
  60 с не было ни данных, ни ping/pong.

## Статусы сообщений

Вопрос пользователя и пустая заготовка ответа сохраняются в одной транзакции.
Дальше статус ответа зависит от того, чем кончилась генерация:

| Ситуация | Результат |
|---|---|
| Ответ дошёл до конца | `complete` |
| Клиент прислал `cancel` | частичный текст, `cancelled` |
| Клиент отключился или сервер останавливается | частичный текст, `interrupted` |
| Ошибка до первого токена | вопрос и заготовка удаляются, клиент предлагает повторить |
| Ошибка после первых токенов | частичный текст, `error` |
| Сервер упал посреди генерации | при следующем старте `streaming` → `interrupted` |

## Сессия

На каждое соединение — одна `chat.Session` с тремя видами горутин:

```
readLoop  ──(команды)──►  startGeneration / cancel
                                │
                       go generate(ctx) ──► Provider.Stream ──(delta)──► send(token)
                                                                              │
writeLoop ◄──────────────────── out chan ServerMsg (буфер 64) ◄───────────────┘
   └── единственный, кто пишет данные в conn; там же ping
```

- `gorilla/websocket` не допускает конкурентной записи, поэтому данные
  пишет только `writeLoop`.
- `send` не блокируется навсегда: после закрытия сессии сообщение
  отбрасывается, и генерация не зависает.
- Ответ сохраняется в БД с контекстом без отмены (`context.WithoutCancel`
  и таймаут 5 с), иначе отменённая генерация не смогла бы записать
  частичный текст.
- При остановке (Ctrl+C, SIGTERM) сервер перестаёт принимать запросы,
  отменяет активные генерации и ждёт, пока они сохранят ответы, и только
  потом закрывает БД. На всё — 10 с.

SQLite работает в режиме WAL с `busy_timeout=5000` и включёнными внешними
ключами.

## Gemini

Запросы идут в `streamGenerateContent?alt=sse` напрямую через `net/http`.
У HTTP-клиента нет общего таймаута, чтобы не обрывать длинные ответы: стрим
ограничен контекстом генерации, а ожидание заголовков ответа — 60 с.
Ответ `429` или `RESOURCE_EXHAUSTED` превращается в ошибку `rate_limited`,
остальные сбои — в `provider_error`.

Gemini доступен не из всех стран, учитывайте регион сервера.

## Тесты

```sh
make test
```

Покрыты конфиг, REST (`httptest`), хранилище на `:memory:`, mock, парсинг
SSE Gemini на подменённом сервере и WebSocket-сессия целиком: стрим,
отмена, `busy`, обрыв соединения и сохранение статусов.

## Деплой

`make build-linux` собирает статический бинарник без cgo. На VPS его
достаточно запустить под systemd с переменными окружения из файла, а перед
ним поставить reverse proxy с TLS (например, Caddy), чтобы клиент ходил
по `https://` и `wss://`. Адреса прописываются в
`app/config/production.json`.
