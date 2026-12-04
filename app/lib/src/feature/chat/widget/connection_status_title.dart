import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:material_ui/material_ui.dart';

/// {@template connection_status_title}
/// Подзаголовок AppBar со статусом соединения: «Подключение…» или
/// «Нет соединения». При установленном соединении пусто.
/// {@endtemplate}
class ConnectionStatusTitle extends StatelessWidget {
  /// {@macro connection_status_title}
  const ConnectionStatusTitle({super.key});

  static const Duration _duration = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final connection = ChatScope.connectionOf(context, listen: true);
    final isOffline = ChatScope.isOfflineOf(context, listen: true);

    // «Подключение…» — только при первом подключении. После обрыва до
    // восстановления держится «Нет соединения»: попытки переподключения
    // идут часто, и подпись моргала бы
    final label = isOffline
        ? l10n.chatOffline
        : switch (connection) {
            WsStatus.connected => null,
            WsStatus.connecting ||
            WsStatus.reconnecting ||
            WsStatus.offline => l10n.chatConnecting,
          };

    // AnimatedSize — чтобы заголовок над подписью сдвигался плавно
    return AnimatedSize(
      duration: _duration,
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: _duration,
        child: label == null
            ? const SizedBox.shrink(key: ValueKey('connected'))
            : Text(
                label,
                key: ValueKey(label),
                style: context.textTheme.labelSmall?.copyWith(
                  color: context.colorScheme.onSurfaceVariant,
                ),
              ),
      ),
    );
  }
}
