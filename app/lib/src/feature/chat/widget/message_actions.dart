import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template message_actions}
/// Ряд действий под ответом, как в ChatGPT/Claude: пока только
/// «Скопировать».
/// {@endtemplate}
class MessageActions extends StatelessWidget {
  /// {@macro message_actions}
  const MessageActions({required this.text, super.key});

  /// Текст ответа, который копируется
  final String text;

  static const double _iconSize = 18;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: context.l10n.chatCopy,
        visualDensity: VisualDensity.compact,
        color: context.colorScheme.onSurfaceVariant,
        icon: const Icon(Icons.content_copy_rounded, size: _iconSize),
        onPressed: () {
          unawaited(HapticFeedback.selectionClick());
          unawaited(context.copyToClipboard(text));
        },
      ),
    ],
  );
}
