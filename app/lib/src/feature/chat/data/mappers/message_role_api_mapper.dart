import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:client_api/client_api.dart';

extension MessageRoleApiMapper on MessageRoleDto {
  MessageRole toDomain() => switch (this) {
    MessageRoleDto.user => MessageRole.user,
    MessageRoleDto.assistant => MessageRole.assistant,
  };
}
