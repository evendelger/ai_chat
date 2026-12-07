import 'dart:async';

import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/answer_typing_scope.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template composer}
/// Поле ввода вопроса с кнопкой «Отправить» / «Стоп».
///
/// Без соединения печатать можно, отправлять нельзя. «Стоп» доступна всё
/// время генерации ответа и пока он допечатывается на экране: сервер
/// заканчивает раньше. Она останавливает печать там, где она есть, отменяет
/// генерацию, если та ещё идёт, и ответ сохраняется таким, каким его видно.
/// {@endtemplate}
class Composer extends StatefulWidget {
  /// {@macro composer}
  const Composer({super.key});

  static const double _radius = 24;

  static const double _buttonSize = 36;

  static const int _maxLines = 6;

  static const Duration _duration = Duration(milliseconds: 180);

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final TextEditingController _controller = TextEditingController();

  final FocusNode _focusNode = FocusNode();

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || !ChatScope.canSendOf(context)) return;

    unawaited(HapticFeedback.lightImpact());
    ChatScope.send(context, text);
    _controller.clear();
    _focusNode.unfocus();
  }

  void _stop() {
    unawaited(HapticFeedback.lightImpact());
    final frozen = AnswerTypingScope.maybeOf(context)?.freeze();
    ChatScope.stop(
      context,
      requestId: frozen?.requestId,
      shown: frozen?.shown,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colorScheme = context.colorScheme;
    final isGenerating =
        ChatScope.isGeneratingOf(context, listen: true) ||
        (AnswerTypingScope.maybeOf(context, listen: true)?.isTyping ?? false);
    final canSend = ChatScope.canSendOf(context, listen: true);
    final isOffline = ChatScope.isOfflineOf(context, listen: true);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        UIConfig.kListPadding,
        UIConfig.kBottomPadding,
        UIConfig.kListPadding,
        UIConfig.kBottomPadding,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          border: Border.all(color: colorScheme.outline),
          borderRadius: BorderRadius.circular(Composer._radius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 6, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  minLines: 1,
                  maxLines: Composer._maxLines,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: context.textTheme.bodyLarge,
                  decoration: InputDecoration(
                    hintText: isOffline ? l10n.chatOffline : l10n.chatInputHint,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: Composer._duration,
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: isGenerating
                    ? _ComposerButton(
                        key: const ValueKey('stop'),
                        icon: Icons.stop_rounded,
                        tooltip: l10n.chatStop,
                        onPressed: _stop,
                      )
                    : ValueListenableBuilder<TextEditingValue>(
                        key: const ValueKey('send'),
                        valueListenable: _controller,
                        builder: (context, value, _) => _ComposerButton(
                          icon: Icons.arrow_upward_rounded,
                          tooltip: l10n.actionSend,
                          onPressed: canSend && value.text.trim().isNotEmpty
                              ? _send
                              : null,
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

/// Круглая кнопка Composer. Неактивна, если [onPressed] — `null`
class _ComposerButton extends StatelessWidget {
  const _ComposerButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;

  final String tooltip;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;

    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(Composer._buttonSize),
        minimumSize: const Size.square(Composer._buttonSize),
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        disabledBackgroundColor: colorScheme.outline,
        disabledForegroundColor: colorScheme.onSurfaceVariant,
      ),
    );
  }
}
