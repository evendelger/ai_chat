import 'package:ai_chat/src/core/model/model.dart';

enum ChatsErrorType {
  unknown,
  deleteChat,
  getChats,
}

final class ChatsException implements ApiException {
  const ChatsException([this.type = ChatsErrorType.unknown, this.message]);

  final ChatsErrorType type;

  @override
  final String? message;
}
