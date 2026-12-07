import 'package:ai_chat/src/feature/settings/database/settings_dao.dart';
import 'package:ai_chat/src/feature/settings/enum/theme_type.dart';
import 'package:ai_chat/src/feature/settings/model/settings_data.dart';

abstract interface class ISettingsRepository {
  /// Настройки, сохранённые на устройстве (читаются синхронно)
  SettingsData get data;

  Future<void> setTheme(AppThemeType value);
}

final class SettingsRepository implements ISettingsRepository {
  SettingsRepository({
    required this._settingsDao,
  });

  final ISettingsDao _settingsDao;

  @override
  Future<void> setTheme(AppThemeType value) =>
      _settingsDao.themeMode.setValue(value.name);

  @override
  SettingsData get data {
    final themeMode = _settingsDao.themeMode.value;

    return SettingsData(
      themeType:
          AppThemeType.values
              .where((type) => type.name == themeMode)
              .firstOrNull ??
          AppThemeType.system,
    );
  }
}
