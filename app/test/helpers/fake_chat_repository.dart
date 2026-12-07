import 'dart:async';

import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/data/repository/chat_repository.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:ai_chat/src/feature/settings/data/repository/settings_repository.dart';

import 'fake_chats_repository.dart';

/// Отправленный вопрос
typedef SentMessage = ({String requestId, String text, String? chatId});

/// Фейковый [IChatRepository]: события сервера и статусы соединения
/// подаются тестом через [emitEvent] / [emitStatus]
final class FakeChatRepository implements IChatRepository {
  final StreamController<ChatServerEvent> _events =
      StreamController.broadcast();

  final StreamController<WsStatus> _status = StreamController.broadcast();

  /// Отправленные вопросы
  final List<SentMessage> sent = [];

  /// Id отменённых запросов
  final List<String> cancelled = [];

  /// `keep` отмен, в том же порядке, что [cancelled]
  final List<int?> cancelledKeep = [];

  /// История, которую вернёт [getMessages]
  List<ChatMessage> history = const [];

  bool _connected = false;

  void emitEvent(ChatServerEvent event) => _events.add(event);

  void emitStatus(WsStatus status) {
    _connected = status == WsStatus.connected;
    _status.add(status);
  }

  Future<void> dispose() async {
    await _events.close();
    await _status.close();
  }

  @override
  Stream<ChatServerEvent> get events => _events.stream;

  @override
  Stream<WsStatus> get status => _status.stream;

  @override
  Future<List<ChatMessage>> getMessages({required String chatId}) async =>
      history;

  @override
  void send({
    required String requestId,
    required String text,
    String? chatId,
  }) {
    if (!_connected) throw const NetworkException();
    sent.add((requestId: requestId, text: text, chatId: chatId));
  }

  @override
  void cancel({required String requestId, int? keep}) {
    if (!_connected) throw const NetworkException();
    cancelled.add(requestId);
    cancelledKeep.add(keep);
  }
}

/// [IRepositoryStorage] с фейками чата и списка чатов. Настройки тестам
/// не нужны
final class FakeRepositoryStorage implements IRepositoryStorage {
  FakeRepositoryStorage({required this.chat, FakeChatsRepository? chats})
    : chats = chats ?? FakeChatsRepository();

  @override
  final FakeChatRepository chat;

  @override
  final FakeChatsRepository chats;

  @override
  ISettingsRepository get settings => throw UnimplementedError();
}
