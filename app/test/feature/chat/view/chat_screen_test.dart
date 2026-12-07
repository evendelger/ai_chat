import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/view/chat_screen.dart';
import 'package:ai_chat/src/feature/chat/widget/typing_indicator.dart';
import 'package:ai_chat/src/feature/chat/widget/welcome_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  /// Кадры без `pumpAndSettle`: `TypingIndicator` анимируется бесконечно
  /// Анимации, начатые после кадра, получают первый тик в следующем
  Future<void> pumpFrames(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Отправляет [text] и возвращает id запроса
  Future<String> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip(l10n.actionSend));
    await pumpFrames(tester);
    return repository.sent.last.requestId;
  }

  Future<void> emit(WidgetTester tester, ChatServerEvent event) async {
    repository.emitEvent(event);
    await pumpFrames(tester);
  }

  /// Открывает чат из истории
  Future<void> openChat(WidgetTester tester, List<ChatMessage> history) async {
    repository.history = history;
    ChatScope.open(
      tester.element(find.byType(ChatScreen)),
      chatId: 'chat',
      title: 'Чат',
    );
    await pumpFrames(tester);
  }

  List<ChatMessage> longHistory() => [
    for (var i = 0; i < 20; i++)
      ChatMessage(
        id: 'm$i',
        role: i.isEven ? MessageRole.user : MessageRole.assistant,
        content: 'Сообщение $i\n\n${'Длинный текст ответа. ' * 10}',
        status: MessageStatus.complete,
        createdAt: DateTime.utc(2026),
      ),
  ];

  Finder richText(String text) => find.textContaining(text, findRichText: true);

  /// Последнее сообщение чата — ответ
  ChatMessage lastMessage(WidgetTester tester) {
    final context = tester.element(find.byType(ChatScreen));
    return ChatScope.messageOf(
      context,
      ChatScope.messageIdsOf(context).ids.last,
    )!;
  }

  ScrollPosition listPosition(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  /// Абзацы ответа, вместе выше экрана
  Future<void> streamParagraphs(
    WidgetTester tester,
    String requestId, {
    int count = 6,
  }) async {
    for (var i = 0; i < count; i++) {
      await emit(
        tester,
        ChatServerEvent.delta(
          requestId: requestId,
          delta: 'Абзац $i. ${'Текст ответа модели. ' * 12}\n\n',
        ),
      );
    }
  }

  /// Даёт допечатать ответ: печать идёт с ровной скоростью и отстаёт
  /// от быстрого стрима
  Future<void> typeOut(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  double scrollToBottomOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byTooltip(l10n.chatScrollToBottom),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  IconButton sendButton(WidgetTester tester) => tester.widget<IconButton>(
    find.widgetWithIcon(IconButton, Icons.arrow_upward_rounded),
  );

  /// Перехватывает буфер обмена и вибро: возвращает, что в них попало
  ({List<String> clipboard, List<String> haptics}) mockPlatform(
    WidgetTester tester,
  ) {
    final clipboard = <String>[];
    final haptics = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        final arguments = call.arguments;
        switch (call.method) {
          case 'Clipboard.setData' when arguments is Map<Object?, Object?>:
            clipboard.add(arguments['text']! as String);
          case 'HapticFeedback.vibrate' when arguments is String:
            haptics.add(arguments);
        }
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return (clipboard: clipboard, haptics: haptics);
  }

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
      await pumpFrames(tester);

      expect(repository.sent.single.text, 'Привет');
      expect(find.byType(WelcomeView), findsNothing);
      expect(find.text('Привет'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      await tester.tap(find.byTooltip(l10n.chatStop));
      await pumpFrames(tester);
      expect(repository.cancelled.single, repository.sent.single.requestId);
      // Ничего не показано — сервер не сохранит ни символа
      expect(repository.cancelledKeep.single, 0);
      expect(find.text(l10n.chatAnswerCancelled), findsOneWidget);
    });

    testWidgets('тап по подсказке отправляет её', (tester) async {
      await pumpScreen(tester);
      await connect(tester);

      await tester.tap(find.text(l10n.chatSuggestionExplain));
      await pumpFrames(tester);

      expect(repository.sent.single.text, l10n.chatSuggestionExplain);
      expect(find.byType(WelcomeView), findsNothing);
      expect(find.text(l10n.chatSuggestionExplain), findsOneWidget);
      expect(find.byType(TypingIndicator), findsOneWidget);
      expect(find.byTooltip(l10n.chatStop), findsOneWidget);
    });

    testWidgets('без соединения подсказки неактивны', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text(l10n.chatSuggestionExplain));
      await tester.pumpAndSettle();

      expect(repository.sent, isEmpty);
      expect(find.byType(WelcomeView), findsOneWidget);
    });
    group('AssistantMessage', () {
      testWidgets('индикатор набора → текст → действия', (tester) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        expect(find.byType(TypingIndicator), findsOneWidget);

        await emit(
          tester,
          ChatServerEvent.started(
            requestId: requestId,
            chatId: 'chat',
            messageId: 'answer',
          ),
        );
        // Ответ начался, но текста ещё нет
        expect(find.byType(TypingIndicator), findsOneWidget);

        await emit(
          tester,
          ChatServerEvent.delta(requestId: requestId, delta: 'Здравствуйте!'),
        );
        expect(find.byType(TypingIndicator), findsNothing);
        expect(richText('Здравствуйте!'), findsOneWidget);
        expect(find.byTooltip(l10n.chatCopy), findsNothing);

        await emit(
          tester,
          ChatServerEvent.finished(
            requestId: requestId,
            status: MessageStatus.complete,
          ),
        );
        expect(richText('Здравствуйте!'), findsOneWidget);
        expect(find.byTooltip(l10n.chatCopy), findsOneWidget);
        expect(find.byTooltip(l10n.actionSend), findsOneWidget);
      });

      testWidgets('по done ответ допечатывается, а не появляется целиком', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        // Быстрее, чем печатается: хвост остаётся на после done
        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta: '${'Текст ответа модели. ' * 60}Последнее слово',
          ),
        );
        await emit(
          tester,
          ChatServerEvent.finished(
            requestId: requestId,
            status: MessageStatus.complete,
          ),
        );
        expect(richText('Последнее слово'), findsNothing);
        expect(find.byTooltip(l10n.chatCopy), findsNothing);

        await typeOut(tester);
        expect(richText('Последнее слово'), findsOneWidget);
        expect(find.byTooltip(l10n.chatCopy), findsOneWidget);
      });

      testWidgets('«Стоп» остаётся, пока ответ допечатывается после done', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta: '${'Текст ответа модели. ' * 60}Последнее слово',
          ),
        );
        await emit(
          tester,
          ChatServerEvent.finished(
            requestId: requestId,
            status: MessageStatus.complete,
          ),
        );
        expect(find.byTooltip(l10n.chatStop), findsOneWidget);

        // Генерация на сервере уже кончилась, но печать останавливается
        // там, где она есть: остаток не показывается, а сервер обрезает
        // сохранённый ответ до показанного
        await tester.tap(find.byTooltip(l10n.chatStop));
        await pumpFrames(tester);
        final answer = lastMessage(tester);
        expect(answer.status, MessageStatus.cancelled);
        expect(answer.content, isNotEmpty);
        expect(repository.cancelled.single, requestId);
        expect(repository.cancelledKeep.single, answer.content.runes.length);
        expect(find.text(l10n.chatAnswerCancelled), findsOneWidget);
        expect(find.byTooltip(l10n.chatStop), findsNothing);
        expect(find.byTooltip(l10n.actionSend), findsOneWidget);

        await typeOut(tester);
        expect(richText('Последнее слово'), findsNothing);
        expect(lastMessage(tester).content, answer.content);
      });

      testWidgets('«Стоп» посреди стрима: опоздавшие токены не показываются', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.started(
            requestId: requestId,
            chatId: 'chat',
            messageId: 'answer',
          ),
        );
        // Эмодзи — суррогатная пара: обрезка не должна её разрезать
        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta: '${'Текст 👋 ответа модели. ' * 60}Последнее слово',
          ),
        );

        await tester.tap(find.byTooltip(l10n.chatStop));
        await pumpFrames(tester);
        final answer = lastMessage(tester);
        expect(answer.status, MessageStatus.cancelled);
        expect(answer.content, isNotEmpty);
        expect(
          '${'Текст 👋 ответа модели. ' * 60}Последнее слово',
          startsWith(answer.content),
        );
        expect(repository.cancelledKeep.single, answer.content.runes.length);
        // Генерация ещё идёт: «Стоп» до `done`
        expect(find.byTooltip(l10n.chatStop), findsOneWidget);

        // Токены, отправленные сервером до отмены, и `done`
        await emit(
          tester,
          ChatServerEvent.delta(requestId: requestId, delta: ' Хвост'),
        );
        await emit(
          tester,
          ChatServerEvent.finished(
            requestId: requestId,
            status: MessageStatus.cancelled,
          ),
        );
        await typeOut(tester);

        expect(lastMessage(tester).content, answer.content);
        expect(richText('Последнее слово'), findsNothing);
        expect(richText('Хвост'), findsNothing);
        expect(find.text(l10n.chatAnswerCancelled), findsOneWidget);
        expect(find.byTooltip(l10n.actionSend), findsOneWidget);
      });

      testWidgets('«Стоп» исчезает, когда ответ допечатан', (tester) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta: 'Текст ответа модели. ' * 60,
          ),
        );
        await emit(
          tester,
          ChatServerEvent.finished(
            requestId: requestId,
            status: MessageStatus.complete,
          ),
        );
        await typeOut(tester);

        expect(find.byTooltip(l10n.chatStop), findsNothing);
        expect(find.byTooltip(l10n.actionSend), findsOneWidget);
      });

      testWidgets('таблица появляется по строкам, пока приходит', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.started(
            requestId: requestId,
            chatId: 'chat',
            messageId: 'answer',
          ),
        );
        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta:
                '| Язык | Год |\n|---|---|\n| Dart | 2011 |\n| Go | 2009 |\n',
          ),
        );
        // Строка показывается, когда началась следующая: gpt_markdown
        // держит последнюю строку, пока не убедится, что она целая.
        // Раньше, чем он отпускает придержанное по тишине (1,5 с)
        await tester.pump(const Duration(milliseconds: 300));
        expect(richText('Dart'), findsOneWidget);
        expect(richText('Go'), findsNothing);

        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta: '| Rust | 2010 |\n',
          ),
        );
        expect(richText('Go'), findsOneWidget);
      });

      testWidgets('остановленный ответ подписан «Остановлено»', (tester) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.delta(requestId: requestId, delta: 'Частичный'),
        );
        await emit(
          tester,
          ChatServerEvent.finished(
            requestId: requestId,
            status: MessageStatus.cancelled,
          ),
        );

        expect(find.text(l10n.chatAnswerCancelled), findsOneWidget);
        expect(richText('Частичный'), findsOneWidget);
      });

      testWidgets('обрыв соединения → «Ответ прерван»', (tester) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.delta(requestId: requestId, delta: 'Частичный'),
        );

        repository.emitStatus(WsStatus.reconnecting);
        await pumpFrames(tester);

        expect(find.text(l10n.chatAnswerInterrupted), findsOneWidget);
        expect(find.byType(TypingIndicator), findsNothing);
      });

      testWidgets('ошибка до первого токена → «Повторить» отправляет снова', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.failed(
            requestId: requestId,
            error: const ChatException(ChatErrorType.rateLimited),
          ),
        );

        // В ответе и в toast
        expect(find.text(l10n.chatErrorRateLimited), findsWidgets);
        await tester.tap(find.text(l10n.actionRetry));
        await pumpFrames(tester);

        expect(repository.sent, hasLength(2));
        expect(repository.sent.last.text, 'Привет');
        expect(find.text('Привет'), findsOneWidget);
        expect(find.byType(TypingIndicator), findsOneWidget);
        // Дать toast исчезнуть
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('ошибка после токенов — без «Повторить»', (tester) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.delta(requestId: requestId, delta: 'Частичный'),
        );
        await emit(
          tester,
          ChatServerEvent.failed(
            requestId: requestId,
            error: const ChatException(ChatErrorType.provider),
          ),
        );

        expect(find.text(l10n.chatErrorProvider), findsWidgets);
        expect(find.text(l10n.actionRetry), findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });
    });

    group('Долгий тап', () {
      final history = [
        ChatMessage(
          id: 'q',
          role: MessageRole.user,
          content: 'Вопрос',
          status: MessageStatus.complete,
          createdAt: DateTime.utc(2026),
        ),
        ChatMessage(
          id: 'a',
          role: MessageRole.assistant,
          content: 'Ответ с **разметкой**',
          status: MessageStatus.complete,
          createdAt: DateTime.utc(2026),
        ),
      ];

      testWidgets('по вопросу → «Скопировать» кладёт его в буфер', (
        tester,
      ) async {
        final platform = mockPlatform(tester);
        await pumpScreen(tester);
        await openChat(tester, history);

        await tester.longPress(find.text('Вопрос'));
        await tester.pumpAndSettle();
        expect(platform.haptics, contains('HapticFeedbackType.mediumImpact'));

        await tester.tap(find.text(l10n.chatCopy));
        await tester.pumpAndSettle();

        expect(platform.clipboard, ['Вопрос']);
        expect(find.text(l10n.chatCopy), findsNothing);
        expect(find.text(l10n.copiedLabel), findsOneWidget);
        // Дать toast исчезнуть
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('по ответу копируется markdown целиком', (tester) async {
        final platform = mockPlatform(tester);
        await pumpScreen(tester);
        await openChat(tester, history);

        await tester.longPress(richText('Ответ с'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.chatCopy));
        await tester.pumpAndSettle();

        expect(platform.clipboard, ['Ответ с **разметкой**']);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('меню закрывается без копирования', (tester) async {
        final platform = mockPlatform(tester);
        await pumpScreen(tester);
        await openChat(tester, history);

        await tester.longPress(find.text('Вопрос'));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 100));
        await tester.pumpAndSettle();

        expect(find.text(l10n.chatCopy), findsNothing);
        expect(platform.clipboard, isEmpty);
      });

      testWidgets('ответ, который ещё приходит, меню не открывает', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Привет');
        await emit(
          tester,
          ChatServerEvent.delta(requestId: requestId, delta: 'Частичный'),
        );

        await tester.longPress(richText('Частичный'));
        await pumpFrames(tester);

        expect(find.text(l10n.chatCopy), findsNothing);
      });
    });

    group('MessageList', () {
      testWidgets('чат из истории открывается с конца', (tester) async {
        await pumpScreen(tester);
        await openChat(tester, longHistory());

        expect(find.text('Чат'), findsOneWidget);
        expect(richText('Сообщение 19'), findsOneWidget);
        expect(find.text('Сообщение 0', findRichText: true), findsNothing);
        expect(scrollToBottomOpacity(tester), 0);
      });

      testWidgets('переход к новому чату не показывает ошибку истории', (
        tester,
      ) async {
        await pumpScreen(tester);
        await openChat(tester, longHistory());

        ChatScope.open(tester.element(find.byType(ChatScreen)));
        // Кадры посреди перехода: уходящий список ещё в дереве
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          expect(find.text(l10n.chatErrorGetMessages), findsNothing);
        }
        await tester.pumpAndSettle();

        expect(find.byType(WelcomeView), findsOneWidget);
      });

      testWidgets('«↓» появляется вдали от конца и возвращает к нему', (
        tester,
      ) async {
        await pumpScreen(tester);
        await openChat(tester, longHistory());

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await pumpFrames(tester);
        expect(scrollToBottomOpacity(tester), 1);

        await tester.tap(find.byTooltip(l10n.chatScrollToBottom));
        await pumpFrames(tester);
        expect(scrollToBottomOpacity(tester), 0);
        expect(richText('Сообщение 19'), findsOneWidget);
      });

      testWidgets('длинный ответ: список идёт за новым текстом', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Вопрос');
        await streamParagraphs(tester, requestId);
        await typeOut(tester);

        final position = listPosition(tester);
        expect(position.maxScrollExtent, greaterThan(0));
        expect(position.pixels, position.maxScrollExtent);
        expect(richText('Абзац 5.'), findsOneWidget);
        expect(scrollToBottomOpacity(tester), 0);
      });

      testWidgets('пролистали вверх — список не идёт за текстом', (
        tester,
      ) async {
        await pumpScreen(tester);
        await connect(tester);
        final requestId = await send(tester, 'Вопрос');
        await streamParagraphs(tester, requestId, count: 4);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 200));
        await pumpFrames(tester);
        final pixels = listPosition(tester).pixels;

        await emit(
          tester,
          ChatServerEvent.delta(
            requestId: requestId,
            delta: 'Хвост. ${'Текст ответа модели. ' * 12}',
          ),
        );
        final position = listPosition(tester);
        expect(position.pixels, pixels);
        expect(position.maxScrollExtent, greaterThan(pixels));
        expect(scrollToBottomOpacity(tester), 1);
      });

      testWidgets(
        'на iOS у конца список оттягивается и возвращается',
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
        (tester) async {
          await pumpScreen(tester);
          await openChat(tester, longHistory());

          final gesture = await tester.startGesture(
            tester.getCenter(find.byType(CustomScrollView)),
          );
          for (var i = 0; i < 5; i++) {
            await gesture.moveBy(const Offset(0, -20));
            await tester.pump();
          }
          final position = listPosition(tester);
          expect(position.pixels, greaterThan(position.maxScrollExtent));

          await gesture.up();
          await pumpFrames(tester);
          expect(position.pixels, position.maxScrollExtent);
        },
      );

      testWidgets('отправленный вопрос уезжает к верху экрана', (tester) async {
        await pumpScreen(tester);
        await connect(tester);
        await openChat(tester, longHistory());

        await send(tester, 'Новый вопрос');

        final listTop = tester.getTopLeft(find.byType(CustomScrollView)).dy;
        final bubbleTop = tester
            .getTopLeft(
              find
                  .ancestor(
                    of: find.text('Новый вопрос'),
                    matching: find.byType(DecoratedBox),
                  )
                  .first,
            )
            .dy;
        expect(bubbleTop - listTop, moreOrLessEquals(24, epsilon: 1));
        expect(find.byType(TypingIndicator), findsOneWidget);
        // Экран занят новой парой, «↓» не нужна
        expect(scrollToBottomOpacity(tester), 0);
      });
    });
  });
}
