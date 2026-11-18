part of 'settings_bloc.dart';

@freezed
sealed class SettingsEvent with _$SettingsEvent {
  const factory SettingsEvent.setTheme({
    required AppThemeType themeType,
  }) = _SettingsEventSetTheme;
}
