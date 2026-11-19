/// Команда серверу.
sealed class ClientCommand {
  const ClientCommand();
  Map<String, Object?> toJson();
}

final class UserMessageCommand extends ClientCommand {
  const UserMessageCommand({required this.id, required this.text, this.chatId});
  final String id;
  final String text;
  final String? chatId;

  @override
  Map<String, Object?> toJson() => {
    'type': 'user_message',
    'id': id,
    'text': text,
    if (chatId != null) 'chat_id': chatId,
  };
}

final class CancelCommand extends ClientCommand {
  const CancelCommand({required this.id});
  final String id;

  @override
  Map<String, Object?> toJson() => {'type': 'cancel', 'id': id};
}
