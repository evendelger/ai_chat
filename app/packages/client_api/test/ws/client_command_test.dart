import 'package:client_api/client_api.dart';
import 'package:test/test.dart';

void main() {
  group('UserMessageCommand.toJson', () {
    test('json с chatId содержит поле', () {
      final json = const UserMessageCommand(
        id: 'r1',
        text: 'hi',
        chatId: 'c1',
      ).toJson();

      expect(json, {
        'type': 'user_message',
        'id': 'r1',
        'text': 'hi',
        'chat_id': 'c1',
      });
    });

    test('json без chatId не содержит поля', () {
      final json = const UserMessageCommand(
        id: 'r1',
        text: 'hi',
      ).toJson();

      expect(json, {'type': 'user_message', 'id': 'r1', 'text': 'hi'});
    });
  });

  group('CancelCommand.toJson', () {
    test('json корректно содержит все поля', () {
      final json = const CancelCommand(id: 'r1').toJson();

      expect(json, {'type': 'cancel', 'id': 'r1'});
    });

    test('keep уходит, только когда задан', () {
      final json = const CancelCommand(id: 'r1', keep: 0).toJson();

      expect(json, {'type': 'cancel', 'id': 'r1', 'keep': 0});
    });
  });
}
