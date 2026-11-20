import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/utils/logger.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/v4.dart';

/// {@template client_id_storage}
/// Хранилище `client_id` — UUID устройства, который уходит в заголовке
/// `X-Client-Id`. Сервер показывает только чаты этого `client_id`.
/// {@endtemplate}
abstract interface class IClientIdStorage {
  /// Возвращает сохранённый `client_id`, а при первом запуске
  /// генерирует и сохраняет новый
  Future<String> getOrCreate();
}

/// {@macro client_id_storage}
///
/// На iOS значение лежит в Keychain и переживает переустановку приложения,
/// на Android удаляется вместе с приложением.
final class ClientIdStorage implements IClientIdStorage {
  /// {@macro client_id_storage}
  ClientIdStorage(this._secureStorage);

  final FlutterSecureStorage _secureStorage;

  static const String _clientKey = '${Config.prefsNamespace}.client_id';

  @override
  Future<String> getOrCreate() async {
    final saved = await _read();
    if (saved != null) return saved;

    final newKey = const UuidV4().generate();
    try {
      await _secureStorage.write(key: _clientKey, value: newKey);
    } on Object catch (e, st) {
      // Не валим старт приложения: в этой сессии работаем с новым id,
      // при следующем запуске попробуем сохранить снова
      mainTalker.handle(e, st, 'ClientIdStorage: не удалось сохранить id');
    }
    return newKey;
  }

  /// Чтение может упасть на Android, если ключ Keystore испорчен
  /// (например, после восстановления из бэкапа). Тогда считаем, что id нет:
  /// старые чаты станут недоступны, но приложение запустится
  Future<String?> _read() async {
    try {
      return await _secureStorage.read(key: _clientKey);
    } on Object catch (e, st) {
      mainTalker.handle(e, st, 'ClientIdStorage: не удалось прочитать id');
      return null;
    }
  }
}
