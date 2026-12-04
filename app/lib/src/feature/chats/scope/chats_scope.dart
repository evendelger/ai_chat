import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chats/bloc/chats_bloc.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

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

  /// Загрузить список чатов и дождаться конца загрузки, для
  /// `RefreshIndicator`
  static Future<void> refresh(BuildContext context) async {
    final bloc = context.read<ChatsBloc>();
    // Подписка до события: состояние «загружено» не будет пропущено
    final done = bloc.stream.firstWhere((state) => !state.isFetching);
    bloc.add(const ChatsEvent.load());
    await done;
  }

  /// Удалить чат
  static UnaryScopeMethod<String> get delete =>
      _scope.unary((context, chatId) => ChatsEvent.delete(chatId: chatId));

  /// Слушатель ошибок списка: [onError] вызывается на каждую новую ошибку
  static Widget errorListener({
    required void Function(BuildContext context, AppException error) onError,
    required Widget child,
  }) => BlocListener<ChatsBloc, ChatsState>(
    listenWhen: (previous, current) =>
        current.error != null && !identical(previous.error, current.error),
    listener: (context, state) => onError(context, state.error!),
    child: child,
  );

  @override
  Widget build(BuildContext context) => BlocProvider<ChatsBloc>(
    create: (context) => ChatsBloc(
      chatRepository: context.repository.chat,
      chatsRepository: context.repository.chats,
    )..add(const ChatsEvent.load()),
    child: child,
  );
}
