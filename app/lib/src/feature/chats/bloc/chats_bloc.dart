import 'dart:async';

import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/feature/chat/data/repository/chat_repository.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:ai_chat/src/feature/chats/data/repository/chats_repository.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart' as bloc_concurrency;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:rxdart/rxdart.dart';

part 'chats_bloc.freezed.dart';
part 'chats_event.dart';
part 'chats_state.dart';

/// {@template chats_bloc}
/// Список чатов: загрузка, удаление и добавление чатов, которые сервер
/// создал по первому сообщению.
/// {@endtemplate}
class ChatsBloc extends Bloc<ChatsEvent, ChatsState> {
  /// {@macro chats_bloc}
  ChatsBloc({required this._chatRepository, required this._chatsRepository})
    : super(const ChatsState.fetching()) {
    on<_ChatsEventLoad>(
      _onLoad,
      // Повторный запрос во время загрузки не нужен
      transformer: bloc_concurrency.droppable(),
    );
    on<_ChatsEventDelete>(
      _onDelete,
      // По очереди: повторное удаление того же чата увидит, что его уже нет
      transformer: bloc_concurrency.sequential(),
    );
    on<_ChatsEventChatCreated>(_onChatCreated);

    _chatCreatedSubscription = _chatRepository.events
        .whereType<ChatCreated>()
        .listen((created) => add(ChatsEvent.chatCreated(created: created)));
  }

  final IChatRepository _chatRepository;

  final IChatsRepository _chatsRepository;

  late final StreamSubscription<ChatCreated> _chatCreatedSubscription;

  Future<void> _onLoad(_ChatsEventLoad event, Emitter<ChatsState> emit) async {
    emit(ChatsState.fetching(chats: state.chats));

    try {
      final chats = await _chatsRepository.getChats();
      emit(ChatsState.loaded(chats: chats));
    } on AppException catch (e) {
      emit(ChatsState.error(exception: e, chats: state.chats));
    }
  }

  Future<void> _onDelete(
    _ChatsEventDelete event,
    Emitter<ChatsState> emit,
  ) async {
    final chatId = event.chatId;
    if (!state.chats.any((c) => c.id == chatId)) return;

    try {
      await _chatsRepository.deleteChat(chatId: chatId);
      emit(
        state.copyWith(
          chats: state.chats.where((c) => c.id != chatId).toList(),
        ),
      );
    } on AppException catch (e) {
      emit(ChatsState.error(exception: e, chats: state.chats));
    }
  }

  void _onChatCreated(_ChatsEventChatCreated event, Emitter<ChatsState> emit) {
    final created = event.created;
    // Чат мог уже прийти в загруженном списке
    if (state.chats.any((c) => c.id == created.chatId)) return;

    // copyWith сохраняет текущую фазу загрузки
    emit(state.copyWith(chats: [_summaryOf(created), ...state.chats]));
  }

  ChatSummary _summaryOf(ChatCreated created) => ChatSummary(
    id: created.chatId,
    title: created.title,
    updatedAt: DateTime.now(),
  );

  @override
  Future<void> close() {
    unawaited(_chatCreatedSubscription.cancel());
    return super.close();
  }
}
