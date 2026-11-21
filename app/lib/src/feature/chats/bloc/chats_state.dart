part of 'chats_bloc.dart';

/// Состояние списка чатов.
///
/// [chats] есть во всех вариантах, свежие чаты — сверху.
@freezed
sealed class ChatsState with _$ChatsState {
  /// Идёт загрузка списка
  const factory ChatsState.fetching({
    @Default(<ChatSummary>[]) List<ChatSummary> chats,
  }) = ChatsFetching;

  /// Список загружен
  const factory ChatsState.loaded({
    @Default(<ChatSummary>[]) List<ChatSummary> chats,
  }) = ChatsLoaded;

  /// Загрузка или удаление завершились ошибкой
  const factory ChatsState.error({
    required AppException exception,
    @Default(<ChatSummary>[]) List<ChatSummary> chats,
  }) = ChatsError;

  const ChatsState._();

  bool get isFetching => this is ChatsFetching;

  bool get isLoaded => this is ChatsLoaded;

  bool get isError => this is ChatsError;

  AppException? get error => switch (this) {
    final ChatsError state => state.exception,
    _ => null,
  };
}
