import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/view/chat_screen.dart';
import 'package:ai_chat/src/feature/chat/widget/welcome_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/helpers.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ru'));

  late FakeChatRepository repository;

  setUp(() => repository = FakeChatRepository());

  tearDown(() => repository.dispose());

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpApp(
      const ChatScope(child: ChatScreen()),
      repository: FakeRepositoryStorage(chat: repository),
    );
    await tester.pumpAndSettle();
  }

  Future<void> connect(WidgetTester tester) async {
    repository.emitStatus(WsStatus.connected);
    await tester.pumpAndSettle();
  }

  IconButton sendButton(WidgetTester tester) => tester.widget<IconButton>(
    find.widgetWithIcon(IconButton, Icons.arrow_upward_rounded),
  );

  group('ChatScreen', () {
    testWidgets('новый чат показывает приветствие и подсказки', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.text(l10n.appName), findsOneWidget);
      expect(find.byType(WelcomeView), findsOneWidget);
      expect(find.text(l10n.chatWelcomeTitle), findsOneWidget);
      expect(find.text(l10n.chatSuggestionExplain), findsOneWidget);
      expect(find.text(l10n.chatSuggestionCode), findsOneWidget);
    });

    testWidgets('подзаголовок показывает статус соединения', (tester) async {
      await pumpScreen(tester);
      expect(find.text(l10n.chatConnecting), findsOneWidget);

      await connect(tester);
      expect(find.text(l10n.chatConnecting), findsNothing);
      expect(find.text(l10n.chatOffline), findsNothing);

      repository.emitStatus(WsStatus.reconnecting);
      await tester.pumpAndSettle();
      // В подзаголовке и в подсказке поля ввода
      expect(find.text(l10n.chatOffline), findsNWidgets(2));
    });

    testWidgets('попытки переподключения не сбрасывают «Нет соединения»', (
      tester,
    ) async {
      await pumpScreen(tester);
      await connect(tester);
      repository.emitStatus(WsStatus.reconnecting);
      await tester.pumpAndSettle();

      // Сервер недоступен: WsClient чередует connecting и reconnecting
      repository.emitStatus(WsStatus.connecting);
      await tester.pumpAndSettle();
      expect(find.text(l10n.chatConnecting), findsNothing);
      expect(find.text(l10n.chatOffline), findsNWidgets(2));

      await connect(tester);
      expect(find.text(l10n.chatOffline), findsNothing);
      expect(find.text(l10n.chatInputHint), findsOneWidget);
    });

    testWidgets('«Отправить» активна только с текстом и соединением', (
      tester,
    ) async {
      await pumpScreen(tester);
      await tester.enterText(find.byType(TextField), 'Привет');
      await tester.pump();
      expect(sendButton(tester).onPressed, isNull);

      await connect(tester);
      expect(sendButton(tester).onPressed, isNotNull);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(sendButton(tester).onPressed, isNull);
    });

    testWidgets('отправка → «Стоп» → отмена запроса', (tester) async {
      await pumpScreen(tester);
      await connect(tester);

      await tester.enterText(find.byType(TextField), '  Привет  ');
      await tester.pump();
      await tester.tap(find.byTooltip(l10n.actionSend));
      await tester.pumpAndSettle();

      expect(repository.sent.single.text, 'Привет');
      expect(find.byType(WelcomeView), findsNothing);
      expect(find.text('Привет'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      await tester.tap(find.byTooltip(l10n.chatStop));
      await tester.pumpAndSettle();
      expect(repository.cancelled.single, repository.sent.single.requestId);
    });

    testWidgets('тап по подсказке отправляет её', (tester) async {
      await pumpScreen(tester);
      await connect(tester);

      await tester.tap(find.text(l10n.chatSuggestionExplain));
      await tester.pumpAndSettle();

      expect(repository.sent.single.text, l10n.chatSuggestionExplain);
      expect(find.byType(WelcomeView), findsNothing);
      expect(find.byTooltip(l10n.chatStop), findsOneWidget);
    });

    testWidgets('без соединения подсказки неактивны', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text(l10n.chatSuggestionExplain));
      await tester.pumpAndSettle();

      expect(repository.sent, isEmpty);
      expect(find.byType(WelcomeView), findsOneWidget);
    });
  });
}
