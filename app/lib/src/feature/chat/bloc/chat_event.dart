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

  /// Остановить ответ: генерацию на сервере и печать на экране. Ответ
  /// остаётся таким, каким его успел увидеть пользователь.
  ///
  /// [requestId] — ответ, который печатается на экране, [shown] — сколько
  /// его code unit'ов показано. Без них останавливается генерируемый ответ,
  /// весь пришедший текст которого уже показан
  const factory ChatEvent.stopPressed({String? requestId, int? shown}) =
      _ChatEventStopPressed;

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
