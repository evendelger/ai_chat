import 'package:client_api/client_api.dart';
import 'package:test/test.dart';

void main() {
  group('ServerEvent.fromJson', () {
    group('известные типы', () {
      test('ready', () {
        final event = ServerEvent.fromJson({'type': 'ready', 'model': 'm'});

        expect(event, isA<ReadyEvent>().having((e) => e.model, 'model', 'm'));
      });

      test('chat_created', () {
        final event = ServerEvent.fromJson({
          'type': 'chat_created',
          'id': 'r1',
          'chat_id': 'c1',
          'title': 'Привет',
        });

        expect(
          event,
          isA<ChatCreatedEvent>()
              .having((e) => e.id, 'id', 'r1')
              .having((e) => e.chatId, 'chatId', 'c1')
              .having((e) => e.title, 'title', 'Привет'),
        );
      });

      test('start', () {
        final event = ServerEvent.fromJson({
          'type': 'start',
          'id': 'r1',
          'chat_id': 'c1',
          'message_id': 'm2',
        });

        expect(
          event,
          isA<StartEvent>()
              .having((e) => e.id, 'id', 'r1')
              .having((e) => e.chatId, 'chatId', 'c1')
              .having((e) => e.messageId, 'messageId', 'm2'),
        );
      });

      test('token', () {
        final event = ServerEvent.fromJson({
          'type': 'token',
          'id': 'r1',
          'delta': 'Здрав',
        });

        expect(
          event,
          isA<TokenEvent>()
              .having((e) => e.id, 'id', 'r1')
              .having((e) => e.delta, 'delta', 'Здрав'),
        );
      });

      test('done', () {
        final event = ServerEvent.fromJson({
          'type': 'done',
          'id': 'r1',
          'reason': 'cancelled',
        });

        expect(
          event,
          isA<DoneEvent>()
              .having((e) => e.id, 'id', 'r1')
              .having((e) => e.reason, 'reason', DoneReasonDto.cancelled),
        );
      });

      test('error', () {
        final event = ServerEvent.fromJson({
          'type': 'error',
          'id': 'r1',
          'code': 'rate_limited',
          'message': 'slow down',
        });

        expect(
          event,
          isA<ErrorEvent>()
              .having((e) => e.id, 'id', 'r1')
              .having((e) => e.code, 'code', WsErrorCodeDto.rateLimited)
              .having((e) => e.message, 'message', 'slow down'),
        );
      });
    });

    group('error', () {
      test('без id и message — id == null, message пустой', () {
        final event = ServerEvent.fromJson({'type': 'error', 'code': 'busy'});

        expect(
          event,
          isA<ErrorEvent>()
              .having((e) => e.id, 'id', isNull)
              .having((e) => e.message, 'message', isEmpty),
        );
      });

      test('id не строкой — id == null, без исключения', () {
        final event = ServerEvent.fromJson({
          'type': 'error',
          'id': 5,
          'code': 'busy',
        });

        expect(event, isA<ErrorEvent>().having((e) => e.id, 'id', isNull));
      });
    });

    group('незнакомые значения enum → unknown', () {
      test('done.reason', () {
        final event = ServerEvent.fromJson({
          'type': 'done',
          'id': 'r1',
          'reason': 'weird',
        });

        expect(
          event,
          isA<DoneEvent>().having(
            (e) => e.reason,
            'reason',
            DoneReasonDto.unknown,
          ),
        );
      });

      test('error.code', () {
        final event = ServerEvent.fromJson({'type': 'error', 'code': 'weird'});

        expect(
          event,
          isA<ErrorEvent>().having(
            (e) => e.code,
            'code',
            WsErrorCodeDto.unknown,
          ),
        );
      });
    });

    group('мусор → UnknownEvent', () {
      final cases = <String, Map<String, Object?>>{
        'неизвестный type': {'type': 'weird', 'id': 'r1'},
        'нет type': {'id': 'r1', 'delta': 'x'},
        'type не строкой': {'type': 1},
        'нет обязательного поля': {'type': 'token', 'id': 'r1'},
        'поле не того типа': {'type': 'token', 'id': 'r1', 'delta': 5},
      };

      for (final MapEntry(key: name, value: json) in cases.entries) {
        test(name, () {
          expect(ServerEvent.fromJson(json), isA<UnknownEvent>());
        });
      }
    });
  });
}
