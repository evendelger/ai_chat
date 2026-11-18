import 'package:ai_chat/src/feature/settings/enum/theme_type.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'settings_data.freezed.dart';

/// Локальные настройки приложения
@freezed
abstract class SettingsData with _$SettingsData {
  const factory SettingsData({
    required AppThemeType themeType,
  }) = _SettingsData;
}
