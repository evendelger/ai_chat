import 'package:ai_chat/src/core/model/model.dart';

enum ChatErrorType {
  unknown,
  getMessages,
  busy,
  rateLimited,
  provider,
}

final class ChatException implements ApiException {
  const ChatException([this.type = ChatErrorType.unknown, this.message]);

  final ChatErrorType type;

  @override
  final String? message;
}
