import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chats/scope/chats_scope.dart';
import 'package:ai_chat/src/feature/chats/widget/chat_tile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template chats_drawer}
/// Боковое меню: «Новый чат» и список чатов.
///
/// Список перезагружается при каждом открытии меню, как в ChatGPT: чаты
/// могли измениться с другого устройства того же клиента.
/// {@endtemplate}
class ChatsDrawer extends StatefulWidget {
  /// {@macro chats_drawer}
  const ChatsDrawer({super.key});

  @override
  State<ChatsDrawer> createState() => _ChatsDrawerState();
}

class _ChatsDrawerState extends State<ChatsDrawer> {
  ValueListenable<bool>? _isMenuOpen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isMenuOpen = AppSideMenu.maybeOf(context)?.isOpen;
    if (!identical(isMenuOpen, _isMenuOpen)) {
      _isMenuOpen?.removeListener(_onMenuOpenChanged);
      _isMenuOpen = isMenuOpen?..addListener(_onMenuOpenChanged);
    }
  }

  void _onMenuOpenChanged() {
    if (_isMenuOpen?.value ?? false) ChatsScope.load(context);
  }

  void _showError(BuildContext context, AppException error) {
    // При пустом списке ошибку показывает заглушка
    if (ChatsScope.chatsOf(context).isEmpty) return;
    unawaited(
      context.showMessage(
        error.localized(context),
        dialogType: MessageType.error,
      ),
    );
  }

  @override
  void dispose() {
    _isMenuOpen?.removeListener(_onMenuOpenChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChatsScope.errorListener(
    onError: _showError,
    child: const SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 8),
          _NewChatButton(),
          SizedBox(height: 8),
          Expanded(child: _ChatsList()),
        ],
      ),
    ),
  );
}

class _NewChatButton extends StatelessWidget {
  const _NewChatButton();

  static const double _radius = 12;

  void _onPressed(BuildContext context) {
    unawaited(HapticFeedback.selectionClick());
    // На приветствии новый чат уже открыт
    if (!ChatScope.isWelcomeOf(context)) ChatScope.open(context);
    AppSideMenu.maybeOf(context)?.close();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(_radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onPressed(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.edit_square, size: 22),
              const SizedBox(width: 12),
              Text(
                context.l10n.chatNew,
                style: context.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ChatsList extends StatelessWidget {
  const _ChatsList();

  @override
  Widget build(BuildContext context) {
    final chats = ChatsScope.chatsOf(context, listen: true);
    final isFetching = ChatsScope.isFetchingOf(context, listen: true);
    final error = ChatsScope.errorOf(context, listen: true);
    final bottomPadding = context.screenPadding.bottom + 8;

    if (chats.isEmpty && isFetching) return const _ChatsSkeleton();

    if (chats.isEmpty && error != null) {
      return AppErrorPlaceholder(
        isCompact: true,
        message: error.localized(context),
        onRetry: () => ChatsScope.load(context),
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: () => ChatsScope.refresh(context),
      child: chats.isEmpty
          ? CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyPlaceholder(text: context.l10n.chatsEmpty),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: bottomPadding),
              itemCount: chats.length,
              separatorBuilder: (_, _) => const SizedBox(height: 2),
              itemBuilder: (context, index) {
                final chat = chats[index];
                return ChatTile(key: ValueKey(chat.id), chat: chat);
              },
            ),
    );
  }
}

/// Заглушка первой загрузки: строки разной длины, как названия чатов
class _ChatsSkeleton extends StatelessWidget {
  const _ChatsSkeleton();

  static const List<double> _widthFactors = [0.7, 0.5, 0.8, 0.45, 0.6, 0.75];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final factor in _widthFactors)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: AppSkeleton(width: (constraints.maxWidth - 40) * factor),
          ),
      ],
    ),
  );
}
