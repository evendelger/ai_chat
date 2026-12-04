# client_api

Dart-пакет с контрактом сервера AI Chat: REST-клиент, DTO и сообщения
WebSocket-протокола. Без зависимостей от Flutter, приложение подключает его
по пути (`packages/client_api`).

Протокол описан в [../../../server/README.md](../../../server/README.md).

## Что внутри

| Что | Где |
|---|---|
| `ClientApi` — Retrofit-клиент: `GET /chats`, `GET /chats/{id}/messages`, `DELETE /chats/{id}` | `lib/src/client_api.dart` |
| DTO чатов и сообщений, обёртка ответа `ApiResponse<T>` | `lib/src/model/` |
| Команды клиента (`UserMessageCommand`, `CancelCommand`) и события сервера (`ServerEvent` и наследники) | `lib/src/ws/` |

События сервера — `sealed`-иерархия: `ServerEvent.fromJson` разбирает их по
полю `type`, а незнакомый тип превращает в `UnknownEvent`, чтобы новый
сервер не ронял старого клиента.

## Разработка

Сгенерированные файлы (`*.g.dart`, `*.freezed.dart`) в git не лежат:

```sh
dart pub get
dart run build_runner build -d
dart test
```
