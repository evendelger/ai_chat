import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:client_api/client_api.dart';

extension WsErrorCodeApiMapper on WsErrorCodeDto {
  ChatException toDomain() => ChatException(
    switch (this) {
      WsErrorCodeDto.busy => ChatErrorType.busy,
      WsErrorCodeDto.rateLimited => ChatErrorType.rateLimited,
      WsErrorCodeDto.providerError => ChatErrorType.provider,
      _ => ChatErrorType.unknown,
    },
  );
}
