import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:ai_chat/src/feature/chats/scope/chats_scope.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template chat_tile}
/// Чат в боковом меню.
///
/// Тап открывает чат и закрывает меню, долгий тап предлагает удалить чат.
/// Открытый чат выделен.
/// {@endtemplate}
class ChatTile extends StatelessWidget {
  /// {@macro chat_tile}
  const ChatTile({required this.chat, super.key});

  final ChatSummary chat;

  static const double _radius = 12;

  void _open(BuildContext context, {required bool isSelected}) {
    unawaited(HapticFeedback.selectionClick());
    // Открытый чат не перезагружается, меню просто закрывается
    if (!isSelected) {
      ChatScope.open(context, chatId: chat.id, title: chat.title);
    }
    AppSideMenu.maybeOf(context)?.close();
  }

  Future<void> _delete(BuildContext context) async {
    unawaited(HapticFeedback.mediumImpact());
    final confirmed = await _confirmDelete(context);
    if (!confirmed || !context.mounted) return;

    ChatsScope.delete(context, chat.id);
    // Удалён открытый чат: показывается новый
    if (ChatScope.chatIdOf(context) == chat.id) ChatScope.open(context);
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final l10n = context.l10n;

    final result = await showAdaptiveDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        final isCupertino = switch (Theme.of(context).platform) {
          TargetPlatform.iOS || TargetPlatform.macOS => true,
          _ => false,
        };

        Widget action(String label, {required bool result}) => isCupertino
            ? CupertinoDialogAction(
                isDestructiveAction: result,
                onPressed: () => Navigator.of(context).pop(result),
                child: Text(label),
              )
            : TextButton(
                onPressed: () => Navigator.of(context).pop(result),
                style: result
                    ? TextButton.styleFrom(
                        foregroundColor: context.colorScheme.error,
                      )
                    : null,
                child: Text(label),
              );

        return AlertDialog.adaptive(
          title: Text(l10n.chatDeleteTitle),
          content: Text(l10n.chatDeleteText(chat.title)),
          actions: [
            action(l10n.actionCancel, result: false),
            action(l10n.actionDelete, result: true),
          ],
        );
      },
    );

    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isSelected = ChatScope.chatIdOf(context, listen: true) == chat.id;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Material(
        color: isSelected
            ? colorScheme.surfaceContainerHighest
            : Colors.transparent,
        borderRadius: BorderRadius.circular(_radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, isSelected: isSelected),
          onLongPress: () => unawaited(_delete(context)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Text(
              chat.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.bodyLarge?.copyWith(
                fontWeight: isSelected ? FontWeight.w600 : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
