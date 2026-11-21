import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:keyboard_controller/keyboard_controller.dart';

/// {@template message_list}
/// Список сообщений открытого чата.
///
/// Черновой вариант: сообщения идут по одному, без якоря у верха экрана.
/// Скролл по варианту B, виджеты сообщений и «↓» — этап 4 шага 12.
///
/// [bottomInset] — высота, которую закрывают Composer и клавиатура: на неё
/// список отступает снизу, а прокрученные сообщения уходят под Composer.
/// {@endtemplate}
class MessageList extends StatelessWidget {
  /// {@macro message_list}
  const MessageList({required this.bottomInset, super.key});

  final ValueListenable<double> bottomInset;

  @override
  Widget build(BuildContext context) {
    final ids = ChatScope.messageIdsOf(context, listen: true);
    final keyboard = KeyboardScope.of(context);

    return KeyboardDismissRegion(
      child: ValueListenableBuilder<bool>(
        valueListenable: keyboard.interactiveDismissSupported,
        builder: (context, interactiveDismiss, _) =>
            ValueListenableBuilder<double>(
              valueListenable: bottomInset,
              builder: (context, inset, _) => ListView.builder(
                physics: KeyboardHoldScrollPhysics(
                  keyboard: keyboard,
                  parent: const AlwaysScrollableScrollPhysics(),
                ),
                // Где клавиатура не тянется за пальцем, драг её закрывает
                keyboardDismissBehavior: interactiveDismiss
                    ? ScrollViewKeyboardDismissBehavior.manual
                    : ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  UIConfig.kListPadding,
                  UIConfig.kListPadding,
                  UIConfig.kListPadding,
                  UIConfig.kListPadding + inset,
                ),
                itemCount: ids.length,
                itemBuilder: (context, index) => _MessageItem(
                  key: ValueKey(ids[index]),
                  id: ids[index],
                ),
              ),
            ),
      ),
    );
  }
}

class _MessageItem extends StatelessWidget {
  const _MessageItem({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final message = ChatScope.messageOf(context, id, listen: true);
    if (message == null) return const SizedBox.shrink();

    final isUser = message.role == MessageRole.user;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          message.content.isEmpty ? '…' : message.content,
          style: context.textTheme.bodyLarge,
        ),
      ),
    );
  }
}
