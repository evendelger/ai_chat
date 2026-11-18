import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

/// {@template chat_screen}
/// Экран диалога с моделью.
///
/// Пока заглушка: список сообщений, поле ввода и Drawer со списком чатов
/// появятся на шаге 12 плана.
/// {@endtemplate}
@RoutePage()
class ChatScreen extends StatelessWidget {
  /// {@macro chat_screen}
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.chatLabel)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(UIConfig.kSidePadding),
          child: Text(
            l10n.appName,
            style: context.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
