import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_dto.freezed.dart';
part 'chat_dto.g.dart';

/// Информация о чате
@freezed
abstract class ChatDto with _$ChatDto {
  const factory ChatDto({
    required String id,
    required String title,
    required int updatedAt, // unix ms
  }) = _ChatDto;

  factory ChatDto.fromJson(Map<String, dynamic> json) =>
      _$ChatDtoFromJson(json);
}
