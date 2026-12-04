import 'dart:async';

import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template prompt_suggestions}
/// Горизонтальный ряд подсказок над Composer на приветствии.
///
/// Тап по подсказке сразу отправляет её как вопрос.
/// {@endtemplate}
class PromptSuggestions extends StatelessWidget {
  /// {@macro prompt_suggestions}
  const PromptSuggestions({super.key});

  static const double _height = 40;

  static const double _radius = 20;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final canSend = ChatScope.canSendOf(context, listen: true);
    final suggestions = [
      l10n.chatSuggestionExplain,
      l10n.chatSuggestionCode,
      l10n.chatSuggestionPlan,
      l10n.chatSuggestionIdeas,
    ];

    return SizedBox(
      height: _height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: UIConfig.kListPadding),
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final text = suggestions[index];
          return _SuggestionChip(
            text: text,
            onPressed: canSend ? () => _send(context, text) : null,
          );
        },
      ),
    );
  }

  void _send(BuildContext context, String text) {
    unawaited(HapticFeedback.lightImpact());
    FocusScope.of(context).unfocus();
    ChatScope.send(context, text);
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.text, required this.onPressed});

  final String text;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final shape = RoundedRectangleBorder(
      side: BorderSide(color: colorScheme.outline),
      borderRadius: BorderRadius.circular(PromptSuggestions._radius),
    );

    return AnimatedOpacity(
      opacity: onPressed == null ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: Material(
        color: colorScheme.surface,
        shape: shape,
        child: InkWell(
          onTap: onPressed,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              widthFactor: 1,
              child: Text(text, style: context.textTheme.bodyMedium),
            ),
          ),
        ),
      ),
    );
  }
}
