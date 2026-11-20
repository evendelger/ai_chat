import 'package:ai_chat/src/feature/chat/data/repository/chat_repository.dart';
import 'package:ai_chat/src/feature/chat/model/chat_server_event.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatRepository.mergeDeltas', () {
    test('возвращает пустой список для пустого входа', () {
      expect(ChatRepository.mergeDeltas([]), isEmpty);
    });

    test('склеивает соседние AnswerDelta с одинаковым requestId', () {
      final batch = <ChatServerEvent>[
        const AnswerDelta(requestId: 'r1', delta: 'Привет'),
        const AnswerDelta(requestId: 'r1', delta: ', '),
        const AnswerDelta(requestId: 'r1', delta: 'мир!'),
      ];

      final snapshot = List<ChatServerEvent>.of(batch);

      final result = ChatRepository.mergeDeltas(batch);

      expect(batch, equals(snapshot));
      expect(
        result,
        equals(<ChatServerEvent>[
          const AnswerDelta(requestId: 'r1', delta: 'Привет, мир!'),
        ]),
      );
    });

    test('не склеивает AnswerDelta с разными requestId', () {
      final batch = <ChatServerEvent>[
        const AnswerDelta(requestId: 'r1', delta: 'Часть 1 '),
        const AnswerDelta(requestId: 'r2', delta: 'Другой запрос'),
        const AnswerDelta(requestId: 'r1', delta: 'Часть 2'),
      ];

      final result = ChatRepository.mergeDeltas(batch);

      expect(
        result,
        equals(<ChatServerEvent>[
          const AnswerDelta(requestId: 'r1', delta: 'Часть 1 '),
          const AnswerDelta(requestId: 'r2', delta: 'Другой запрос'),
          const AnswerDelta(requestId: 'r1', delta: 'Часть 2'),
        ]),
      );
    });

    test('прерывает склейку при появлении других событий', () {
      final batch = <ChatServerEvent>[
        const AnswerDelta(requestId: 'r1', delta: 'До '),
        const AnswerFinished(requestId: 'r1', status: MessageStatus.complete),
        const AnswerDelta(requestId: 'r1', delta: 'После'),
      ];

      final result = ChatRepository.mergeDeltas(batch);

      expect(
        result,
        equals(<ChatServerEvent>[
          const AnswerDelta(requestId: 'r1', delta: 'До '),
          const AnswerFinished(requestId: 'r1', status: MessageStatus.complete),
          const AnswerDelta(requestId: 'r1', delta: 'После'),
        ]),
      );
    });

    test('корректно работает с пустыми delta', () {
      final batch = <ChatServerEvent>[
        const AnswerDelta(requestId: 'r1', delta: ''),
        const AnswerDelta(requestId: 'r1', delta: 'Текст'),
        const AnswerDelta(requestId: 'r1', delta: ''),
      ];

      final result = ChatRepository.mergeDeltas(batch);

      expect(
        result,
        equals(<ChatServerEvent>[
          const AnswerDelta(requestId: 'r1', delta: 'Текст'),
        ]),
      );
    });
  });
}
