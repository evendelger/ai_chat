import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/feature/chat/view/chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/helpers.dart';

void main() {
  group('ChatScreen', () {
    testWidgets('рендерится без ошибок', (tester) async {
      await tester.pumpApp(const ChatScreen());

      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text(Config.appName), findsOneWidget);
    });
  });
}
