import 'package:ai_chat/src/feature/chat/data/mappers/ws_error_code_api_mapper.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:client_api/client_api.dart';

extension ServerEventApiMapper on ServerEvent {
  ChatServerEvent? toDomain() => switch (this) {
    TokenEvent(:final id, :final delta) => ChatServerEvent.delta(
      requestId: id,
      delta: delta,
    ),
    DoneEvent(:final id, :final reason) => ChatServerEvent.finished(
      requestId: id,
      status: reason == DoneReasonDto.cancelled
          ? MessageStatus.cancelled
          : MessageStatus.complete,
    ),
    ErrorEvent(:final id, :final code) => ChatServerEvent.failed(
      requestId: id,
      error: code.toDomain(),
    ),
    StartEvent(:final id, :final chatId, :final messageId) =>
      ChatServerEvent.started(
        requestId: id,
        chatId: chatId,
        messageId: messageId,
      ),
    ChatCreatedEvent(:final id, :final chatId, :final title) =>
      ChatServerEvent.chatCreated(
        requestId: id,
        chatId: chatId,
        title: title,
      ),
    ReadyEvent() || UnknownEvent() => null,
  };
}
