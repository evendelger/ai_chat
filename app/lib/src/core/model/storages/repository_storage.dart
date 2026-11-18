import 'package:ai_chat/src/feature/settings/data/repository/settings_repository.dart';
import 'package:ai_chat/src/feature/settings/database/settings_dao.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class IRepositoryStorage {
  ISettingsRepository get settings;
}

final class RepositoryStorage implements IRepositoryStorage {
  RepositoryStorage({
    required this._sharedPreferences,
  });

  final SharedPreferences _sharedPreferences;

  @override
  late final ISettingsRepository settings = SettingsRepository(
    settingsDao: SettingsDao(sharedPreferences: _sharedPreferences),
  );
}
