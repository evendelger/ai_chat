import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chats/bloc/chats_bloc.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// {@template chats_scope}
/// Список чатов для бокового меню. Загружается при создании.
/// {@endtemplate}
class ChatsScope extends StatelessWidget {
  /// {@macro chats_scope}
  const ChatsScope({required this.child, super.key});

  final Widget child;

  static const BlocScope<ChatsEvent, ChatsState, ChatsBloc> _scope =
      BlocScope();

  // --- Data --- //

  /// Чаты, свежие — сверху
  static ScopeData<List<ChatSummary>> get chatsOf =>
      _scope.select((state) => state.chats);

  static ScopeData<bool> get isFetchingOf =>
      _scope.select((state) => state.isFetching);

  static ScopeData<AppException?> get errorOf =>
      _scope.select((state) => state.error);

  // --- Methods --- //

  /// Загрузить список чатов
  static NullaryScopeMethod get load =>
      _scope.nullary((context) => const ChatsEvent.load());

  /// Удалить чат
  static UnaryScopeMethod<String> get delete =>
      _scope.unary((context, chatId) => ChatsEvent.delete(chatId: chatId));

  @override
  Widget build(BuildContext context) => BlocProvider<ChatsBloc>(
    create: (context) => ChatsBloc(
      chatRepository: context.repository.chat,
      chatsRepository: context.repository.chats,
    )..add(const ChatsEvent.load()),
    child: child,
  );
}
