import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_server_event.freezed.dart';

@freezed
sealed class ChatServerEvent with _$ChatServerEvent {
  const ChatServerEvent._();

  const factory ChatServerEvent.chatCreated({
    required String requestId,
    required String chatId,
    required String title,
  }) = ChatCreated;

  const factory ChatServerEvent.started({
    required String requestId,
    required String chatId,
    required String messageId,
  }) = AnswerStarted;

  const factory ChatServerEvent.delta({
    required String requestId,
    required String delta,
  }) = AnswerDelta;

  const factory ChatServerEvent.finished({
    required String requestId,
    required MessageStatus status, // complete | cancelled
  }) = AnswerFinished;

  const factory ChatServerEvent.failed({
    required ChatException error,
    String? requestId,
  }) = RequestFailed;
}
