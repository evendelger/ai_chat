import 'package:client_api/src/ws/done_reason_dto.dart';
import 'package:client_api/src/ws/ws_error_code_dto.dart';

/// Событие от сервера.
sealed class ServerEvent {
  const ServerEvent();

  factory ServerEvent.fromJson(Map<String, Object?> json) => switch (json) {
    {'type': 'ready', 'model': final String model} => ReadyEvent(
      model: model,
    ),
    {
      'type': 'chat_created',
      'id': final String id,
      'chat_id': final String chatId,
      'title': final String title,
    } =>
      ChatCreatedEvent(
        id: id,
        chatId: chatId,
        title: title,
      ),
    {'type': 'token', 'id': final String id, 'delta': final String delta} =>
      TokenEvent(
        id: id,
        delta: delta,
      ),
    {
      'type': 'start',
      'id': final String id,
      'chat_id': final String chatId,
      'message_id': final String messageId,
    } =>
      StartEvent(
        id: id,
        chatId: chatId,
        messageId: messageId,
      ),
    {'type': 'done', 'id': final String id, 'reason': final String reason} =>
      DoneEvent(
        id: id,
        reason: DoneReasonDto.fromJson(reason),
      ),
    {'type': 'error', 'code': final String code} => ErrorEvent(
      id: switch (json['id']) {
        final String id => id,
        _ => null,
      }, // ключа может не быть
      code: WsErrorCodeDto.fromJson(code),
      message: switch (json['message']) {
        final String m => m,
        _ => '',
      }, // только для логов
    ),
    _ => UnknownEvent(json), // новый тип или мусор — не падаем
  };
}

final class TokenEvent extends ServerEvent {
  const TokenEvent({required this.id, required this.delta});
  final String id;
  final String delta;
}

final class StartEvent extends ServerEvent {
  const StartEvent({
    required this.id,
    required this.chatId,
    required this.messageId,
  });
  final String id;
  final String chatId;
  final String messageId;
}

final class DoneEvent extends ServerEvent {
  const DoneEvent({
    required this.id,
    required this.reason,
  });
  final String id;
  final DoneReasonDto reason;
}

final class ErrorEvent extends ServerEvent {
  const ErrorEvent({
    required this.code,
    required this.message,
    this.id,
  });
  final String? id;
  final WsErrorCodeDto code;
  final String message;
}

final class ReadyEvent extends ServerEvent {
  const ReadyEvent({required this.model});
  final String model;
}

final class ChatCreatedEvent extends ServerEvent {
  const ChatCreatedEvent({
    required this.id,
    required this.chatId,
    required this.title,
  });
  final String id;
  final String chatId;
  final String title;
}

final class UnknownEvent extends ServerEvent {
  const UnknownEvent(this.json);
  final Map<String, Object?> json;
}
