import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/feature/chats/data/repository/chats_repository.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';

/// Фейковый [IChatsRepository]: список чатов задаёт тест через [chats]
final class FakeChatsRepository implements IChatsRepository {
  /// Чаты на «сервере», свежие — сверху
  List<ChatSummary> chats = const [];

  /// Id удалённых чатов
  final List<String> deleted = [];

  /// Ошибка, которую бросит [getChats]
  AppException? getChatsError;

  @override
  Future<List<ChatSummary>> getChats() async {
    if (getChatsError case final error?) throw error;
    return chats;
  }

  @override
  Future<void> deleteChat({required String chatId}) async {
    deleted.add(chatId);
    chats = chats.where((c) => c.id != chatId).toList();
  }
}
