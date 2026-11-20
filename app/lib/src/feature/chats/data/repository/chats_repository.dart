import 'package:ai_chat/src/core/utils/api_call.dart';
import 'package:ai_chat/src/feature/chats/data/mappers/chat_api_mapper.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:ai_chat/src/feature/chats/model/chats_exception.dart';
import 'package:client_api/client_api.dart';

abstract interface class IChatsRepository {
  Future<List<ChatSummary>> getChats();

  Future<void> deleteChat({required String chatId});
}

final class ChatsRepository implements IChatsRepository {
  const ChatsRepository(this._api);

  final ClientApi _api;

  @override
  Future<void> deleteChat({required String chatId}) => _call(
    ChatsErrorType.deleteChat,
    () async {
      await _api.deleteChat(chatId: chatId);
    },
  );

  @override
  Future<List<ChatSummary>> getChats() => _call(
    ChatsErrorType.getChats,
    () async {
      final response = await _api.getChats();
      return response.requireData().map((c) => c.toDomain()).toList();
    },
  );

  Future<T> _call<T>(ChatsErrorType type, Future<T> Function() body) => apiCall(
    body,
    fallback: ChatsException(type),
    fromMessage: (m) => ChatsException(type, m),
  );
}
