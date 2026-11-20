import 'package:ai_chat/src/feature/chat/data/mappers/message_role_api_mapper.dart';
import 'package:ai_chat/src/feature/chat/data/mappers/message_status_api_mapper.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:client_api/client_api.dart';

extension ChatMessageApiMapper on ChatMessageDto {
  ChatMessage toDomain() => ChatMessage(
    id: id,
    role: role.toDomain(),
    content: content,
    status: status.toDomain(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(createdAt, isUtc: true),
  );
}
