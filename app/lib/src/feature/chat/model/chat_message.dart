import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_message.freezed.dart';

/// Сообщение чата
@freezed
abstract class ChatMessage with _$ChatMessage {
  const factory ChatMessage({
    required String id,
    required MessageRole role,
    required String content,
    required MessageStatus status,
    required DateTime createdAt,

    /// Id запроса (`user_message.id`), которым сообщение создано в этой
    /// сессии. По нему bloc находит сообщение, к которому относятся
    /// `start`/`token`/`done`/`error`. У сообщений из истории — `null`
    String? requestId,

    /// Причина ошибки при `status == failed`. Тип, а не строка с сервера:
    /// UI выбирает текст через `switch` по enum
    ChatErrorType? errorType,
  }) = _ChatMessage;

  const ChatMessage._();
}
