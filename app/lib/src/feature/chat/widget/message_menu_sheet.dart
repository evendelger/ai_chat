import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/utils/utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Действие над сообщением из [MessageMenuSheet]
enum _MessageAction { copy }

/// {@template message_menu_sheet}
/// Действия над сообщением по долгому тапу: пока только «Скопировать».
/// {@endtemplate}
class MessageMenuSheet extends StatelessWidget {
  /// {@macro message_menu_sheet}
  const MessageMenuSheet._();

  /// Открывает меню и выполняет выбранное действие над [text]
  static Future<void> show(BuildContext context, {required String text}) async {
    unawaited(HapticFeedback.mediumImpact());
    FocusScope.of(context).unfocus();

    final action = await ModalSheetUtils.openSheet<_MessageAction>(
      context,
      isScrollable: false,
      content: const MessageMenuSheet._(),
    );
    if (!context.mounted) return;

    switch (action) {
      case _MessageAction.copy:
        unawaited(context.copyToClipboard(text));
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: ListTile(
        leading: const Icon(Icons.content_copy_rounded),
        title: Text(context.l10n.chatCopy),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          Navigator.of(context).pop(_MessageAction.copy);
        },
      ),
    ),
  );
}
