import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:client_api/client_api.dart';

extension ChatApiMapper on ChatDto {
  ChatSummary toDomain() => ChatSummary(
    id: id,
    title: title,
    updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAt, isUtc: true),
  );
}
