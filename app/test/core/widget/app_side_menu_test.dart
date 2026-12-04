import 'dart:math' as math;

import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group('AppSideMenu', () {
    const menuKey = Key('menu');
    const contentKey = Key('content');

    Future<void> pumpMenu(WidgetTester tester) => tester.pumpApp(
      AppSideMenu(
        menu: const SizedBox.expand(key: menuKey),
        child: Builder(
          builder: (context) => Scaffold(
            key: contentKey,
            body: Center(
              child: TextButton(
                onPressed: AppSideMenu.of(context).open,
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    double screenWidth(WidgetTester tester) =>
        tester.view.physicalSize.width / tester.view.devicePixelRatio;

    double contentLeft(WidgetTester tester) =>
        tester.getTopLeft(find.byKey(contentKey)).dx;

    bool isMenuOpen(WidgetTester tester) => AppSideMenu.of(
      tester.element(find.byKey(contentKey)),
    ).isOpen.value;

    testWidgets('открывается через open и закрывается тапом по контенту', (
      tester,
    ) async {
      await pumpMenu(tester);
      expect(find.byKey(menuKey), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final width = screenWidth(tester);
      final menuWidth = math.min(
        width * AppSideMenu.widthFactor,
        AppSideMenu.maxWidth,
      );
      expect(isMenuOpen(tester), isTrue);
      expect(find.byKey(menuKey), findsOneWidget);
      expect(contentLeft(tester), closeTo(menuWidth, 1));

      // Тап по затемнённому контенту справа от меню
      await tester.tapAt(Offset(width - 10, 300));
      await tester.pumpAndSettle();

      expect(isMenuOpen(tester), isFalse);
      expect(contentLeft(tester), 0);
      expect(find.byKey(menuKey), findsNothing);
    });

    testWidgets('открывается свайпом вправо и закрывается свайпом влево', (
      tester,
    ) async {
      await pumpMenu(tester);

      await tester.fling(find.byKey(contentKey), const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(isMenuOpen(tester), isTrue);

      // Центр контента уже за краем экрана: свайп с видимой его части
      await tester.flingFrom(
        Offset(screenWidth(tester) - 20, 300),
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(isMenuOpen(tester), isFalse);
      expect(contentLeft(tester), 0);
    });

    testWidgets('короткий медленный свайп возвращает меню назад', (
      tester,
    ) async {
      await pumpMenu(tester);

      await tester.drag(find.byKey(contentKey), const Offset(60, 0));
      await tester.pumpAndSettle();

      expect(isMenuOpen(tester), isFalse);
      expect(contentLeft(tester), 0);
    });

    testWidgets('«Назад» закрывает открытое меню', (tester) async {
      await pumpMenu(tester);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(isMenuOpen(tester), isFalse);
      expect(contentLeft(tester), 0);
    });
  });
}
