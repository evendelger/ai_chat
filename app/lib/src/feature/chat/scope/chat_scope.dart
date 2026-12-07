import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/bloc/chat_bloc.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/message_ids.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// {@template chat_scope}
/// Открытый чат: история, отправка вопроса и стрим ответа.
///
/// Один на приложение: чат из списка открывается через [ChatScope.open],
/// а не новым экраном.
/// {@endtemplate}
class ChatScope extends StatelessWidget {
  /// {@macro chat_scope}
  const ChatScope({required this.child, super.key});

  final Widget child;

  static const BlocScope<ChatEvent, ChatState, ChatBloc> _scope = BlocScope();

  // --- Data --- //

  /// Id открытого чата. `null` — новый чат
  static ScopeData<String?> get chatIdOf =>
      _scope.select((state) => state.chatId);

  /// Заголовок открытого чата. `null`, пока сервер не создал чат
  static ScopeData<String?> get titleOf =>
      _scope.select((state) => state.title);

  static ScopeData<WsStatus> get connectionOf =>
      _scope.select((state) => state.connection);

  /// Соединение потеряно и ещё не восстановлено. Не моргает на попытках
  /// переподключения, в отличие от [connectionOf]
  static ScopeData<bool> get isOfflineOf =>
      _scope.select((state) => state.isOffline);

  static ScopeData<bool> get isGeneratingOf =>
      _scope.select((state) => state.isGenerating);

  static ScopeData<bool> get canSendOf =>
      _scope.select((state) => state.canSend);

  static ScopeData<bool> get isLoadingHistoryOf =>
      _scope.select((state) => state.isLoadingHistory);

  /// Новый чат без сообщений: показывается приветствие
  static ScopeData<bool> get isWelcomeOf =>
      _scope.select((state) => state.chatId == null && state.messages.isEmpty);

  /// Id сообщений. Меняется только при изменении набора id, а не на каждый
  /// токен ответа
  static ScopeData<MessageIds> get messageIdsOf => _scope.select(
    (state) => MessageIds(ids: [for (final m in state.messages) m.id]),
  );

  /// Id последнего вопроса, отправленного в этой сессии. `null`, если
  /// вопросов не было или история перезагружена: у сообщений из истории
  /// нет `requestId`
  static ScopeData<String?> get lastSentQuestionIdOf => _scope.select(
    (state) => state.messages.reversed
        .firstWhereOrNull(
          (m) => m.role == MessageRole.user && m.requestId != null,
        )
        ?.id,
  );

  /// Сообщение [id]. С `listen: true` виджет перестраивается только при
  /// изменении этого сообщения
  static ChatMessage? messageOf(
    BuildContext context,
    String id, {
    bool listen = false,
  }) => _scope.select(
    (state) => state.messages.firstWhereOrNull((m) => m.id == id),
  )(context, listen: listen);

  // --- Methods --- //

  /// Открыть чат [chatId] с заголовком [title] или новый чат, если
  /// [chatId] — `null`
  static void open(BuildContext context, {String? chatId, String? title}) =>
      _open(context, (chatId: chatId, title: title));

  static UnaryScopeMethod<({String? chatId, String? title})> get _open =>
      _scope.unary(
        (context, chat) =>
            ChatEvent.opened(chatId: chat.chatId, title: chat.title),
      );

  /// Отправить вопрос
  static UnaryScopeMethod<String> get send =>
      _scope.unary((context, text) => ChatEvent.sendPressed(text: text));

  /// Остановить ответ: генерацию и печать на экране. [requestId] и [shown] —
  /// печатающийся ответ и сколько его показано, см. [ChatEvent.stopPressed]
  static void stop(BuildContext context, {String? requestId, int? shown}) =>
      _stop(context, (requestId: requestId, shown: shown));

  static UnaryScopeMethod<({String? requestId, int? shown})> get _stop =>
      _scope.unary(
        (context, answer) => ChatEvent.stopPressed(
          requestId: answer.requestId,
          shown: answer.shown,
        ),
      );

  /// Повторить запрос, ответ на который завершился ошибкой
  static UnaryScopeMethod<String> get retry => _scope.unary(
    (context, requestId) => ChatEvent.retryPressed(requestId: requestId),
  );

  /// Слушатель ошибок чата: [onError] вызывается на каждую новую ошибку
  static Widget errorListener({
    required void Function(BuildContext context, AppException error) onError,
    required Widget child,
  }) => BlocListener<ChatBloc, ChatState>(
    listenWhen: (previous, current) =>
        current.error != null && !identical(previous.error, current.error),
    listener: (context, state) => onError(context, state.error!),
    child: child,
  );

  @override
  Widget build(BuildContext context) => BlocProvider<ChatBloc>(
    create: (context) => ChatBloc(
      chatRepository: context.repository.chat,
      generateId: const Uuid().v4,
    ),
    child: child,
  );
}
