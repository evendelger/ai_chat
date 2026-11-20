import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_summary.freezed.dart';

/// Информация о чате
@freezed
abstract class ChatSummary with _$ChatSummary {
  const factory ChatSummary({
    required String id,
    required String title,
    required DateTime updatedAt,
  }) = _ChatSummary;

  const ChatSummary._();
}
