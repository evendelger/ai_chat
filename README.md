# AI Chat

[![Server](https://github.com/evendelger/ai_chat/actions/workflows/server.yml/badge.svg)](https://github.com/evendelger/ai_chat/actions/workflows/server.yml)
[![App](https://github.com/evendelger/ai_chat/actions/workflows/app.yml/badge.svg)](https://github.com/evendelger/ai_chat/actions/workflows/app.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Чат с LLM: Flutter-клиент и Go-сервер. Ответ модели приходит по WebSocket
токен за токеном, чаты и история хранятся на сервере в SQLite.

<p align="center">
  <img src=".github/assets/stream.gif" width="280" alt="Стриминг ответа и остановка генерации">
</p>

<p align="center">
  <img src=".github/assets/chat_short.png" width="200" alt="Ответ с блоком кода">
  <img src=".github/assets/chat_long_1.png" width="200" alt="Ответ с таблицей">
  <img src=".github/assets/chat_long_2.png" width="200" alt="Подсветка кода">
  <img src=".github/assets/drawer.png" width="200" alt="Боковое меню со списком чатов">
</p>

```
                    REST: список чатов, история, удаление
Flutter (app/)  ───────────────────────────────────────────►  Go-сервер (server/)  ──SSE──►  Gemini
                ◄═══════════ WebSocket: стрим токенов ═══════►       │
                                                                    └── SQLite (chats, messages)
```

Сервер нужен посередине по трём причинам:

- ключ Gemini нельзя класть в мобильное приложение;
- Gemini стримит ответ через HTTP SSE, сервер перекладывает куски в WebSocket;
- история живёт на сервере и переживает переподключение и переустановку
  приложения.

## Возможности

- стриминг ответа с остановкой генерации посреди ответа;
- markdown в ответах, блоки кода с копированием;
- боковое меню со списком чатов, удаление чата;
- копирование сообщения по долгому нажатию;
- автоматическое переподключение WebSocket с backoff;
- mock-провайдер для разработки без трат лимитов Gemini.

## Структура

```
ai_chat/
├── app/      Flutter-клиент (BLoC, Auto Route, Dio + Retrofit)   → app/README.md
└── server/   Go-сервер (net/http, gorilla/websocket, SQLite)     → server/README.md
```

## Быстрый старт

Нужны Go 1.27+ и Flutter через [FVM](https://fvm.app) (версия в `app/.fvmrc`).

Сервер с mock-провайдером:

```sh
cd server
cp .env.example .env
make run              # http://localhost:8080
```

Клиент, в другом терминале:

```sh
cd app
make config           # config/*.json из *.example.json
fvm flutter pub get
make runner           # кодогенерация
make run              # flavor development
```

Токен в `app/config/development.json` (`APP_TOKEN`) должен совпадать
с `APP_TOKEN` в `server/.env`, по умолчанию оба `dev`. С реального телефона
сервер доступен по локальному IP компьютера: пропишите его в
`API_BASE_URL` и `WS_URL`.

Чтобы отвечала настоящая модель, в `server/.env` задайте `PROVIDER=gemini`,
`GEMINI_API_KEY` и `GEMINI_MODEL` (ключ и модель — в Google AI Studio).

## Авторизация

Полноценного входа нет. Клиент при первом запуске генерирует `client_id`
(UUID) и шлёт его в каждом запросе вместе с общим токеном:

```
Authorization: Bearer <APP_TOKEN>
X-Client-Id: <uuid>
```

Сервер отдаёт только чаты своего `client_id`.

Каждая установка — это свой сервер со своим `APP_TOKEN` и своим ключом Gemini.
Токен закрывает сервер от случайных запросов, но его можно извлечь из сборки
приложения, поэтому от целенаправленных он не защищает. Ущерб от утечки
ограничен: ключ Gemini на free tier без биллинга, и худшее, что случится, —
закончится квота. Rate limit по `client_id` и полноценная авторизация —
в планах.

## Ключевые решения

| Вопрос | Решение | Почему |
|---|---|---|
| Где история | На сервере, в SQLite | Как в ChatGPT и Claude: переподключение и переустановка не теряют контекст, сервер берёт историю из БД по `chat_id` |
| Как клиент получает чаты | REST: `GET /api/chats`, `GET /api/chats/{id}/messages` | Ложится на готовый слой шаблона: Dio + Retrofit в `packages/client_api` |
| Что идёт по WebSocket | Только генерация: вопрос, токены, отмена | Один сокет на приложение, `chat_id` в каждом сообщении |
| БД | SQLite через `modernc.org/sqlite` (чистый Go, без cgo) | Один файл, нет отдельного сервиса, сборка под Linux одной командой |
| Кто пользователь | `client_id` (UUID, создаётся при первом запуске) и общий `APP_TOKEN` | Без регистрации, но посторонние не тратят квоту Gemini |
| Ping/pong | Протокольные WS-фреймы (`gorilla` на сервере, `pingInterval` в Dart) | Прикладные `ping`/`pong` в JSON не нужны |
| Провайдеры | Mock для разработки, Gemini для реальных ответов | Интерфейс UI отлаживается без трат лимитов |
| Перерисовка UI | Токены склеиваются раз в ~40 мс в репозитории | Bloc и UI не перестраиваются на каждый токен, markdown не перепарсивается 100 раз в секунду |

### Почему Go, а не Dart на сервере

- **Задача в профиле Go.** Горутины и каналы естественно ложатся
  на «читаю сокет / пишу в сокет / генерирую ответ», `context` даёт отмену
  из коробки.
- **Хватает стандартной библиотеки:** роутер с методами и `{id}`,
  `net/http`, `database/sql`, `log/slog`, `httptest`. Фреймворки вроде gin
  и echo не нужны.
- **Деплой.** Один статический бинарник: `scp` на VPS и `systemd`.
- **Распространённость.** Dart на сервере (shelf, dart_frog, Serverpod)
  живой, но нишевый. Go — массовый язык бэкенда и хорошее дополнение
  к Flutter.

## Документация

- [server/README.md](server/README.md) — запуск сервера, переменные окружения,
  REST и WebSocket-протокол, устройство сессии;
- [app/README.md](app/README.md) — флейворы, сборка, кодогенерация,
  локализация.

## Лицензия

[MIT](LICENSE)
