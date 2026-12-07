import 'dart:async';
import 'dart:math' as math;

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/answer_typing.dart';
import 'package:ai_chat/src/feature/chat/widget/answer_typing_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/chat_app_bar.dart';
import 'package:ai_chat/src/feature/chat/widget/composer.dart';
import 'package:ai_chat/src/feature/chat/widget/message_list.dart';
import 'package:ai_chat/src/feature/chat/widget/prompt_suggestions.dart';
import 'package:ai_chat/src/feature/chat/widget/welcome_view.dart';
import 'package:auto_route/auto_route.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';

/// {@template chat_screen}
/// Экран диалога с моделью.
///
/// Новый чат без сообщений показывает приветствие с подсказками, иначе —
/// список сообщений.
///
/// Раскладка как у `KeyboardChatView` из `keyboard_controller`: экран не
/// ужимается под клавиатуру, Composer едет за ней в [KeyboardStickyView],
/// а контент отступает снизу на высоту Composer и клавиатуры. Так клавиатура
/// тянется за пальцем без перераскладки всего экрана.
/// {@endtemplate}
@RoutePage()
class ChatScreen extends StatefulWidget {
  /// {@macro chat_screen}
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const Duration _switchDuration = Duration(milliseconds: 250);

  /// Высота Composer вместе с подсказками, без нижней safe area
  final ValueNotifier<double> _composerHeight = ValueNotifier(0);

  /// Высота снизу области контента, которую закрывают Composer и клавиатура
  final ValueNotifier<double> _bottomInset = ValueNotifier(0);

  KeyboardController? _keyboard;

  /// Допечатывается ли ответ: Composer держит «Стоп» и после конца стрима
  final AnswerTyping _typing = AnswerTyping();

  double _safeBottom = 0;

  @override
  void initState() {
    super.initState();
    _composerHeight.addListener(_updateBottomInset);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboard = KeyboardScope.of(context);
    if (!identical(keyboard, _keyboard)) {
      _keyboard?.height.removeListener(_updateBottomInset);
      _keyboard = keyboard..height.addListener(_updateBottomInset);
    }
    _safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    _updateBottomInset();
  }

  /// Контент обрезан по нижней safe area, поэтому клавиатура считается
  /// только выше неё
  void _updateBottomInset() {
    final keyboardHeight = _keyboard?.height.value ?? 0;
    _bottomInset.value =
        _composerHeight.value + math.max(0, keyboardHeight - _safeBottom);
  }

  void _showError(BuildContext context, AppException error) => unawaited(
    context.showMessage(
      error.localized(context),
      dialogType: MessageType.error,
    ),
  );

  @override
  void dispose() {
    _keyboard?.height.removeListener(_updateBottomInset);
    _composerHeight.dispose();
    _bottomInset.dispose();
    _typing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWelcome = ChatScope.isWelcomeOf(context, listen: true);

    return ChatScope.errorListener(
      onError: _showError,
      child: AnswerTypingScope(
        typing: _typing,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: const ChatAppBar(),
          body: Stack(
            children: [
              // Под Composer остаётся полоска нижней safe area: без обрезки
              // в ней были бы видны прокрученные сообщения
              Positioned.fill(
                bottom: _safeBottom,
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: _switchDuration,
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, ?current],
                    ),
                    child: isWelcome
                        ? WelcomeView(
                            key: const ValueKey('welcome'),
                            bottomInset: _bottomInset,
                          )
                        : MessageList(
                            key: const ValueKey('messages'),
                            bottomInset: _bottomInset,
                          ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: KeyboardStickyView(
                  child: AppSizeReporter(
                    onChanged: (size) => _composerHeight.value = size.height,
                    child: ColoredBox(
                      color: context.colorScheme.surface,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isWelcome) const PromptSuggestions(),
                          const Composer(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
