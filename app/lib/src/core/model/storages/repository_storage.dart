import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/data/repository/chat_repository.dart';
import 'package:ai_chat/src/feature/chats/data/repository/chats_repository.dart';
import 'package:ai_chat/src/feature/settings/data/repository/settings_repository.dart';
import 'package:ai_chat/src/feature/settings/database/settings_dao.dart';
import 'package:client_api/client_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class IRepositoryStorage {
  ISettingsRepository get settings;

  IChatRepository get chat;

  IChatsRepository get chats;
}

final class RepositoryStorage implements IRepositoryStorage {
  RepositoryStorage({
    required this._clientApi,
    required this._wsClient,
    required this._sharedPreferences,
  });

  final ClientApi _clientApi;

  final IWsClient _wsClient;

  final SharedPreferences _sharedPreferences;

  @override
  late final ISettingsRepository settings = SettingsRepository(
    settingsDao: SettingsDao(sharedPreferences: _sharedPreferences),
  );

  @override
  late final IChatRepository chat = ChatRepository(_clientApi, _wsClient);

  @override
  late final IChatsRepository chats = ChatsRepository(_clientApi);
}
