part of 'chat_bloc.dart';

/// Состояние экрана чата
@freezed
abstract class ChatState with _$ChatState {
  const factory ChatState({
    /// Id открытого чата. `null` — новый чат, которого ещё нет на сервере
    String? chatId,

    /// Заголовок открытого чата. `null`, пока сервер не создал чат
    String? title,

    /// Сообщения чата в хронологическом порядке
    @Default(<ChatMessage>[]) List<ChatMessage> messages,

    /// Загружается история чата
    @Default(false) bool isLoadingHistory,

    /// Статус соединения с сервером
    @Default(WsStatus.connecting) WsStatus connection,

    /// Соединение потеряно и ещё не восстановлено. В отличие от
    /// [connection] не сбрасывается попытками переподключения
    /// (`connecting`), поэтому UI не моргает «Подключение…» ↔
    /// «Нет соединения», пока сервер недоступен
    @Default(false) bool isOffline,

    /// Id запроса, ответ на который сейчас генерируется
    String? activeRequestId,

    /// Последняя ошибка для показа пользователю. Каждая новая ошибка —
    /// новый экземпляр
    AppException? error,
  }) = _ChatState;

  const ChatState._();

  /// Идёт генерация ответа
  bool get isGenerating => activeRequestId != null;

  /// Можно отправить вопрос: генерации нет и соединение установлено
  bool get canSend => !isGenerating && connection == WsStatus.connected;
}
