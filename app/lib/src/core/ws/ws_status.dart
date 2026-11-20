/// Статус WebSocket-соединения `IWsClient`
enum WsStatus {
  /// Соединения нет, и переподключение не запланировано:
  /// до первого `connect()` и после `close()`
  offline,

  /// Идёт попытка подключения: ждём `channel.ready`
  connecting,

  /// Handshake прошёл, можно отправлять сообщения
  connected,

  /// Соединение упало или попытка не удалась, ждём таймер backoff
  reconnecting,
}
