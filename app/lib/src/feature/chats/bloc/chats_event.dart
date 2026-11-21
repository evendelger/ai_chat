part of 'chats_bloc.dart';

/// События списка чатов.
///
/// [ChatsEvent.chatCreated] — внутреннее событие: его добавляет сам
/// [ChatsBloc].
@freezed
sealed class ChatsEvent with _$ChatsEvent {
  /// Загрузить список чатов
  const factory ChatsEvent.load() = _ChatsEventLoad;

  /// Удалить чат [chatId]
  const factory ChatsEvent.delete({required String chatId}) = _ChatsEventDelete;

  /// На сервере создан новый чат
  const factory ChatsEvent.chatCreated({required ChatCreated created}) =
      _ChatsEventChatCreated;
}
