import 'dart:async';

import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/data/repository/chat_repository.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart' as bloc_concurrency;
import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_bloc.freezed.dart';
part 'chat_event.dart';
part 'chat_state.dart';

/// {@template chat_bloc}
/// Диалог в открытом чате: история, отправка вопроса, стрим ответа и его
/// остановка.
///
/// События сервера относятся к сообщениям по `ChatMessage.requestId`.
/// События запросов, которых нет в [ChatState.messages], игнорируются.
///
/// Обработчики событий разных типов выполняются параллельно, поэтому все
/// обработчики, кроме [ChatEvent.opened] и [ChatEvent.connectionChanged],
/// синхронны: без `await` между ними нет гонок.
/// {@endtemplate}
class ChatBloc extends Bloc<ChatEvent, ChatState> {
  /// {@macro chat_bloc}
  ///
  /// `generateId` создаёт id для каждого запроса.
  ChatBloc({required this._chatRepository, required this._generateId})
    : super(const ChatState()) {
    on<_ChatEventOpened>(
      _onOpened,
      // Открытие другого чата отменяет загрузку истории прежнего
      transformer: bloc_concurrency.restartable(),
    );
    on<_ChatEventSendPressed>(
      _onSendPressed,
      transformer: bloc_concurrency.droppable(),
    );
    on<_ChatEventStopPressed>(_onStopPressed);
    on<_ChatEventRetryPressed>(
      _onRetryPressed,
      transformer: bloc_concurrency.droppable(),
    );
    on<_ChatEventServerEventReceived>(
      _onServerEventReceived,
      transformer: bloc_concurrency.sequential(),
    );
    on<_ChatEventConnectionChanged>(_onConnectionChanged);

    _eventsSubscription = _chatRepository.events.listen(
      (event) => add(ChatEvent.serverEventReceived(event: event)),
    );
    _statusSubscription = _chatRepository.status.listen(
      (status) => add(ChatEvent.connectionChanged(status: status)),
    );
  }

  final IChatRepository _chatRepository;

  final String Function() _generateId;

  late final StreamSubscription<ChatServerEvent> _eventsSubscription;

  late final StreamSubscription<WsStatus> _statusSubscription;

  /// Соединение обрывалось: после восстановления нужно перезагрузить историю
  bool _needsResync = false;

  Future<void> _onOpened(
    _ChatEventOpened event,
    Emitter<ChatState> emit,
  ) async {
    // Генерация прежнего чата отменяется, иначе сервер ответит `busy`
    // на первый вопрос в новом
    if (state.activeRequestId case final requestId?) {
      try {
        _chatRepository.cancel(requestId: requestId);
      } on AppException {
        // Соединения нет — сервер прервёт генерацию сам
      }
    }

    // Сохраняется только статус соединения: он не зависит от чата
    emit(
      ChatState(
        chatId: event.chatId,
        title: event.title,
        connection: state.connection,
      ),
    );

    if (event.chatId case final chatId?) await _loadHistory(chatId, emit);
  }

  void _onSendPressed(_ChatEventSendPressed event, Emitter<ChatState> emit) =>
      _send(event.text, emit);

  void _onStopPressed(_ChatEventStopPressed event, Emitter<ChatState> emit) {
    final requestId = state.activeRequestId;
    if (requestId == null) return;

    // Статус ответа обновится по `done` от сервера
    try {
      _chatRepository.cancel(requestId: requestId);
    } on AppException catch (e) {
      emit(state.copyWith(error: e));
    }
  }

  void _onRetryPressed(_ChatEventRetryPressed event, Emitter<ChatState> emit) {
    // id вопроса совпадает с id запроса
    final question = state.messages.firstWhereOrNull(
      (m) => m.id == event.requestId,
    );
    final answer = state.messages.firstWhereOrNull(
      (m) => m.requestId == event.requestId && m.role == MessageRole.assistant,
    );

    // Повторить можно только ответ, упавший до первого токена: такой вопрос
    // сервер не сохраняет. Иначе вопрос задублируется в истории
    if (question == null ||
        answer == null ||
        answer.status != MessageStatus.failed ||
        answer.content.isNotEmpty) {
      return;
    }

    _send(
      question.content,
      emit,
      base: state.messages
          .where((m) => m.requestId != event.requestId)
          .toList(),
    );
  }

  void _onServerEventReceived(
    _ChatEventServerEventReceived event,
    Emitter<ChatState> emit,
  ) {
    switch (event.event) {
      // Следующие вопросы уходят в созданный чат
      case ChatCreated(:final requestId, :final chatId, :final title)
          when requestId == state.activeRequestId:
        emit(state.copyWith(chatId: chatId, title: title));

      case ChatCreated():
        break;

      // Временный id ответа заменяется серверным
      case AnswerStarted(:final requestId, :final messageId):
        emit(
          state.copyWith(
            messages: _updateAnswer(
              requestId,
              (m) => m.copyWith(id: messageId, status: MessageStatus.streaming),
            ),
          ),
        );

      case AnswerDelta(:final requestId, :final delta):
        emit(
          state.copyWith(
            messages: _updateAnswer(
              requestId,
              (m) => m.copyWith(content: m.content + delta),
            ),
          ),
        );

      case AnswerFinished(:final requestId, :final status):
        emit(
          state.copyWith(
            activeRequestId: _releaseIfActive(requestId),
            messages: _updateAnswer(
              requestId,
              (m) => m.copyWith(status: status),
            ),
          ),
        );

      case RequestFailed(:final requestId?, :final error):
        emit(
          state.copyWith(
            activeRequestId: _releaseIfActive(requestId),
            error: error,
            messages: _updateAnswer(
              requestId,
              (m) => m.copyWith(
                status: MessageStatus.failed,
                errorType: error.type,
              ),
            ),
          ),
        );

      // Ошибка, не относящаяся к запросу
      case RequestFailed(:final error):
        emit(state.copyWith(error: error));
    }
  }

  Future<void> _onConnectionChanged(
    _ChatEventConnectionChanged event,
    Emitter<ChatState> emit,
  ) async {
    final status = event.status;
    final requestId = state.activeRequestId;
    final isDown =
        status == WsStatus.reconnecting || status == WsStatus.offline;

    if (isDown) _needsResync = true;

    // Статус выпускается до await: обработчики этого события выполняются
    // параллельно, и поздний emit перезаписал бы более свежий статус
    emit(
      state.copyWith(
        connection: status,
        isOffline: switch (status) {
          WsStatus.connected => false,
          WsStatus.reconnecting || WsStatus.offline => true,
          WsStatus.connecting => state.isOffline,
        },
        activeRequestId: isDown ? null : requestId,
        messages: isDown && requestId != null
            ? _updateAnswer(
                requestId,
                (m) => m.copyWith(status: MessageStatus.interrupted),
              )
            : state.messages,
      ),
    );

    // За время обрыва ответ на сервере мог измениться
    if (status == WsStatus.connected && _needsResync) {
      _needsResync = false;
      if (state.chatId case final chatId?) await _loadHistory(chatId, emit);
    }
  }

  /// Отправляет вопрос [text] и добавляет его с пустым ответом к [base]
  /// (по умолчанию — к текущим сообщениям).
  ///
  /// Если отправить не удалось, меняется только [ChatState.error].
  void _send(String text, Emitter<ChatState> emit, {List<ChatMessage>? base}) {
    final question = text.trim();
    if (question.isEmpty || !state.canSend) return;

    final requestId = _generateId();
    try {
      _chatRepository.send(
        requestId: requestId,
        chatId: state.chatId,
        text: question,
      );
    } on AppException catch (e) {
      emit(state.copyWith(error: e));
      return;
    }

    final now = DateTime.now().toUtc();
    final userMessage = ChatMessage(
      id: requestId,
      requestId: requestId,
      role: MessageRole.user,
      content: question,
      status: MessageStatus.complete,
      createdAt: now,
    );
    // Временный id: настоящий придёт в `start`
    final answerMessage = ChatMessage(
      id: '$requestId:answer',
      requestId: requestId,
      role: MessageRole.assistant,
      content: '',
      status: MessageStatus.pending,
      createdAt: now,
    );

    emit(
      state.copyWith(
        activeRequestId: requestId,
        messages: [...base ?? state.messages, userMessage, answerMessage],
      ),
    );
  }

  Future<void> _loadHistory(String chatId, Emitter<ChatState> emit) async {
    emit(state.copyWith(isLoadingHistory: true));
    try {
      final messages = await _chatRepository.getMessages(chatId: chatId);
      // Пока шла загрузка, открыли другой чат
      if (state.chatId != chatId) return;
      emit(state.copyWith(messages: messages, isLoadingHistory: false));
    } on AppException catch (e) {
      if (state.chatId != chatId) return;
      emit(state.copyWith(isLoadingHistory: false, error: e));
    }
  }

  /// `activeRequestId` после завершения запроса [requestId]: сбрасывается,
  /// только если завершился активный запрос. Поздний `done` отменённого
  /// запроса не прерывает текущую генерацию
  String? _releaseIfActive(String requestId) =>
      requestId == state.activeRequestId ? null : state.activeRequestId;

  /// Сообщения, в которых ответ на запрос [requestId] заменён
  /// на `update(answer)`
  List<ChatMessage> _updateAnswer(
    String requestId,
    ChatMessage Function(ChatMessage answer) update,
  ) => [
    for (final m in state.messages)
      if (m.requestId == requestId && m.role == MessageRole.assistant)
        update(m)
      else
        m,
  ];

  @override
  Future<void> close() {
    unawaited(_eventsSubscription.cancel());
    unawaited(_statusSubscription.cancel());
    return super.close();
  }
}
