import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Config.replaceLocalhost', () {
    test('на Android подменяет localhost и 127.0.0.1 на 10.0.2.2', () {
      expect(
        Config.replaceLocalhost('ws://localhost:8080/ws', isAndroid: true),
        'ws://10.0.2.2:8080/ws',
      );
      expect(
        Config.replaceLocalhost('http://127.0.0.1:8080/api/', isAndroid: true),
        'http://10.0.2.2:8080/api/',
      );
    });

    test('не на Android адрес не меняется', () {
      expect(
        Config.replaceLocalhost('ws://localhost:8080/ws', isAndroid: false),
        'ws://localhost:8080/ws',
      );
    });

    test('другие хосты и пустая строка не меняются', () {
      const lanUrl = 'ws://192.168.1.10:8080/ws';
      const prodUrl = 'wss://chat.example.com/ws';

      expect(Config.replaceLocalhost(lanUrl, isAndroid: true), lanUrl);
      expect(Config.replaceLocalhost(prodUrl, isAndroid: true), prodUrl);
      expect(Config.replaceLocalhost('', isAndroid: true), '');
    });
  });
}
