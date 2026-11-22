import 'package:freezed_annotation/freezed_annotation.dart';

part 'message_ids.freezed.dart';

/// Id сообщений чата в хронологическом порядке.
///
/// Обёртка нужна ради глубокого `==`: `context.select` по [MessageIds]
/// перестраивает список только при изменении набора id, а не на каждый
/// токен ответа.
@freezed
abstract class MessageIds with _$MessageIds {
  const factory MessageIds({@Default(<String>[]) List<String> ids}) =
      _MessageIds;

  const MessageIds._();

  int get length => ids.length;

  bool get isEmpty => ids.isEmpty;

  bool get isNotEmpty => ids.isNotEmpty;

  String operator [](int index) => ids[index];

  /// Индекс сообщения [id] или `-1`, если его нет
  int indexOf(String id) => ids.indexOf(id);
}
