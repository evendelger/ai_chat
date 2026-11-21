import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/connection_status_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// {@template chat_app_bar}
/// Шапка экрана чата: заголовок чата, статус соединения и «Новый чат».
///
/// «Новый чат» скрыт на приветствии: новый чат уже открыт.
/// {@endtemplate}
class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// {@macro chat_app_bar}
  const ChatAppBar({super.key});

  static const double _height = 56;

  static const Duration _duration = Duration(milliseconds: 200);

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = ChatScope.titleOf(context, listen: true);
    final isWelcome = ChatScope.isWelcomeOf(context, listen: true);

    return AppBar(
      toolbarHeight: _height,
      automaticallyImplyLeading: false,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title ?? l10n.appName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const ConnectionStatusTitle(),
        ],
      ),
      actions: [
        // Место под кнопкой остаётся, чтобы заголовок не сдвигался
        IgnorePointer(
          ignoring: isWelcome,
          child: AnimatedOpacity(
            opacity: isWelcome ? 0 : 1,
            duration: _duration,
            child: IconButton(
              tooltip: l10n.chatNew,
              icon: const Icon(Icons.edit_square),
              onPressed: () {
                unawaited(HapticFeedback.selectionClick());
                FocusScope.of(context).unfocus();
                ChatScope.open(context);
              },
            ),
          ),
        ),
      ],
    );
  }
}
