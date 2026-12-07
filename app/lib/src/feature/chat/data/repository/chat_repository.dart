import 'package:ai_chat/src/core/utils/api_call.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/data/mappers/chat_message_api_mapper.dart';
import 'package:ai_chat/src/feature/chat/data/mappers/server_event_api_mapper.dart';
import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:client_api/client_api.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:rxdart/rxdart.dart';

abstract interface class IChatRepository {
  Future<List<ChatMessage>> getMessages({required String chatId});

  Stream<ChatServerEvent> get events;

  Stream<WsStatus> get status;

  void send({required String requestId, required String text, String? chatId});

  /// Остановить генерацию запроса [requestId]. [keep] — сколько символов
  /// (code points) ответа показано пользователю: сервер сохранит ответ
  /// только до них, даже если генерация уже закончилась
  void cancel({required String requestId, int? keep});
}

final class ChatRepository implements IChatRepository {
  ChatRepository(this._api, this._ws);

  final ClientApi _api;

  final IWsClient _ws;

  @override
  Stream<ChatServerEvent> get events => _ws.messages
      .map((json) => ServerEvent.fromJson(json).toDomain())
      .whereType<ChatServerEvent>()
      .bufferTime(const Duration(milliseconds: 40))
      .where((batch) => batch.isNotEmpty)
      .expand(mergeDeltas);

  /// Склеивает только соседние delta одного запроса.
  /// Порядок не меняется: start/done никогда не обгоняют токены.
  @visibleForTesting
  static List<ChatServerEvent> mergeDeltas(List<ChatServerEvent> batch) {
    final result = <ChatServerEvent>[];
    for (final event in batch) {
      final last = result.lastOrNull;
      if (event is AnswerDelta &&
          last is AnswerDelta &&
          last.requestId == event.requestId) {
        result.last = last.copyWith(delta: last.delta + event.delta);
      } else {
        result.add(event);
      }
    }
    return result;
  }

  @override
  Stream<WsStatus> get status => _ws.status;

  @override
  Future<List<ChatMessage>> getMessages({required String chatId}) => _call(
    ChatErrorType.getMessages,
    () async {
      final response = await _api.getChatMessages(chatId: chatId);
      return response.requireData().map((m) => m.toDomain()).toList();
    },
  );

  @override
  void send({
    required String requestId,
    required String text,
    String? chatId,
  }) => _ws.send(
    UserMessageCommand(id: requestId, chatId: chatId, text: text).toJson(),
  );

  @override
  void cancel({required String requestId, int? keep}) => _ws.send(
    CancelCommand(id: requestId, keep: keep).toJson(),
  );

  Future<T> _call<T>(ChatErrorType type, Future<T> Function() body) => apiCall(
    body,
    fallback: ChatException(type),
    fromMessage: (m) => ChatException(type, m),
  );
}
