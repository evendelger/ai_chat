import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/view/chat_screen.dart';
import 'package:ai_chat/src/feature/chat/widget/welcome_view.dart';
import 'package:ai_chat/src/feature/chats/model/chat_summary.dart';
import 'package:ai_chat/src/feature/chats/model/chats_exception.dart';
import 'package:ai_chat/src/feature/chats/scope/chats_scope.dart';
import 'package:ai_chat/src/feature/chats/widget/chat_tile.dart';
import 'package:ai_chat/src/feature/chats/widget/chats_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/helpers.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ru'));

  late FakeChatRepository chatRepository;
  late FakeChatsRepository chatsRepository;

  setUp(() {
    chatRepository = FakeChatRepository();
    chatsRepository = FakeChatsRepository()
      ..chats = [
        ChatSummary(id: 'a', title: 'Первый', updatedAt: DateTime.utc(2026)),
        ChatSummary(id: 'b', title: 'Второй', updatedAt: DateTime.utc(2026)),
      ];
  });

  tearDown(() => chatRepository.dispose());

  /// Экран чата в боковом меню, как в `MainShell`
  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpApp(
      const ChatsScope(
        child: ChatScope(
          child: AppSideMenu(menu: ChatsDrawer(), child: ChatScreen()),
        ),
      ),
      repository: FakeRepositoryStorage(
        chat: chatRepository,
        chats: chatsRepository,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip(l10n.chatOpenMenu));
    await tester.pumpAndSettle();
  }

  bool isMenuOpen(WidgetTester tester) =>
      AppSideMenu.of(tester.element(find.byType(ChatScreen))).isOpen.value;

  Finder tile(String title) =>
      find.descendant(of: find.byType(ChatTile), matching: find.text(title));

  group('ChatsDrawer', () {
    testWidgets('показывает чаты, тап открывает чат и закрывает меню', (
      tester,
    ) async {
      chatRepository.history = [
        ChatMessage(
          id: 'm',
          role: MessageRole.user,
          content: 'Вопрос из истории',
          status: MessageStatus.complete,
          createdAt: DateTime.utc(2026),
        ),
      ];
      await pumpShell(tester);
      await openMenu(tester);

      expect(isMenuOpen(tester), isTrue);
      expect(tile('Первый'), findsOneWidget);
      expect(tile('Второй'), findsOneWidget);

      await tester.tap(tile('Второй'));
      await tester.pumpAndSettle();

      expect(isMenuOpen(tester), isFalse);
      expect(find.text('Второй'), findsOneWidget);
      expect(find.text('Вопрос из истории'), findsOneWidget);
    });

    testWidgets('удаление открытого чата возвращает приветствие', (
      tester,
    ) async {
      await pumpShell(tester);
      ChatScope.open(
        tester.element(find.byType(ChatScreen)),
        chatId: 'a',
        title: 'Первый',
      );
      await tester.pumpAndSettle();
      await openMenu(tester);

      await tester.longPress(tile('Первый'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.chatDeleteTitle), findsOneWidget);

      await tester.tap(find.text(l10n.actionDelete));
      await tester.pumpAndSettle();

      expect(chatsRepository.deleted, ['a']);
      expect(tile('Первый'), findsNothing);
      expect(tile('Второй'), findsOneWidget);
      expect(find.byType(WelcomeView), findsOneWidget);
    });

    testWidgets('отмена удаления оставляет чат', (tester) async {
      await pumpShell(tester);
      await openMenu(tester);

      await tester.longPress(tile('Первый'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.actionCancel));
      await tester.pumpAndSettle();

      expect(chatsRepository.deleted, isEmpty);
      expect(tile('Первый'), findsOneWidget);
    });

    testWidgets('пустой список показывает заглушку', (tester) async {
      chatsRepository.chats = const [];
      await pumpShell(tester);
      await openMenu(tester);

      expect(find.text(l10n.chatsEmpty), findsOneWidget);
    });

    testWidgets('ошибка загрузки → «Повторить» загружает снова', (
      tester,
    ) async {
      chatsRepository.getChatsError = const ChatsException(
        ChatsErrorType.getChats,
      );
      await pumpShell(tester);
      await openMenu(tester);
      expect(find.text(l10n.chatsErrorGetChats), findsOneWidget);

      chatsRepository.getChatsError = null;
      // `AppButton` пишет подпись заглавными
      await tester.tap(
        find.widgetWithText(AppButton, l10n.actionRetry.toUpperCase()),
      );
      await tester.pumpAndSettle();

      expect(find.text(l10n.chatsErrorGetChats), findsNothing);
      expect(tile('Первый'), findsOneWidget);
    });
  });
}
