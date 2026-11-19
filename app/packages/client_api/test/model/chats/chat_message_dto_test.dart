import 'package:client_api/client_api.dart';
import 'package:test/test.dart';

void main() {
  group('ChatMessageDto.fromJson', () {
    Map<String, Object?> json({String status = 'complete'}) => {
      'id': 'm1',
      'role': 'assistant',
      'content': 'Привет',
      'status': status,
      'created_at': 1763459200123,
    };

    test('разбирает все поля, created_at — snake_case', () {
      expect(
        ChatMessageDto.fromJson(json()),
        const ChatMessageDto(
          id: 'm1',
          role: MessageRoleDto.assistant,
          content: 'Привет',
          status: MessageStatusDto.complete,
          createdAt: 1763459200123,
        ),
      );
    });

    test('незнакомый status → unknown', () {
      expect(
        ChatMessageDto.fromJson(json(status: 'weird')).status,
        MessageStatusDto.unknown,
      );
    });
  });
}
