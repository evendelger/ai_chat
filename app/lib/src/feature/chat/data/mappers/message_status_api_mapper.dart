import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:client_api/client_api.dart';

extension MessageStatusApiMapper on MessageStatusDto {
  MessageStatus toDomain() => switch (this) {
    MessageStatusDto.complete => MessageStatus.complete,
    MessageStatusDto.streaming => MessageStatus.streaming,
    MessageStatusDto.cancelled => MessageStatus.cancelled,
    MessageStatusDto.interrupted => MessageStatus.interrupted,
    MessageStatusDto.error || MessageStatusDto.unknown => MessageStatus.failed,
  };
}
