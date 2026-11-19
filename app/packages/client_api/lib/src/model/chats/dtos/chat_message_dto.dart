import 'package:client_api/src/model/chats/chats.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_message_dto.freezed.dart';
part 'chat_message_dto.g.dart';

/// Сообщение чата
@freezed
abstract class ChatMessageDto with _$ChatMessageDto {
  const factory ChatMessageDto({
    required String id,
    required MessageRoleDto role,
    required String content,
    @JsonKey(unknownEnumValue: MessageStatusDto.unknown)
    required MessageStatusDto status,
    required int createdAt, // unix ms
  }) = _ChatMessageDto;

  factory ChatMessageDto.fromJson(Map<String, dynamic> json) =>
      _$ChatMessageDtoFromJson(json);
}
