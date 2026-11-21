part of 'chat_bloc.dart';

/// События экрана чата.
///
/// [ChatEvent.serverEventReceived] и [ChatEvent.connectionChanged] —
/// внутренние события: их добавляет сам [ChatBloc].
@freezed
sealed class ChatEvent with _$ChatEvent {
  /// Открыть чат [chatId] с заголовком [title] или новый чат, если
  /// [chatId] — `null`
  const factory ChatEvent.opened({String? chatId, String? title}) =
      _ChatEventOpened;

  /// Отправить вопрос [text]
  const factory ChatEvent.sendPressed({required String text}) =
      _ChatEventSendPressed;

  /// Остановить генерацию ответа
  const factory ChatEvent.stopPressed() = _ChatEventStopPressed;

  /// Повторить запрос [requestId], ответ на который завершился ошибкой
  const factory ChatEvent.retryPressed({required String requestId}) =
      _ChatEventRetryPressed;

  /// Пришло событие от сервера
  const factory ChatEvent.serverEventReceived({
    required ChatServerEvent event,
  }) = _ChatEventServerEventReceived;

  /// Изменился статус соединения
  const factory ChatEvent.connectionChanged({required WsStatus status}) =
      _ChatEventConnectionChanged;
}
