import 'package:ai_chat/src/feature/settings/data/repository/settings_repository.dart';
import 'package:ai_chat/src/feature/settings/enum/theme_type.dart';
import 'package:ai_chat/src/feature/settings/model/settings_data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'settings_bloc.freezed.dart';
part 'settings_event.dart';
part 'settings_state.dart';

class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  SettingsBloc({required ISettingsRepository settingsRepository})
    : _settingsRepository = settingsRepository,
      super(SettingsState(data: settingsRepository.data)) {
    on<_SettingsEventSetTheme>(_setTheme);
  }

  final ISettingsRepository _settingsRepository;

  Future<void> _setTheme(
    _SettingsEventSetTheme event,
    Emitter<SettingsState> emit,
  ) async {
    await _settingsRepository.setTheme(event.themeType);
    emit(state.copyWith(data: state.data.copyWith(themeType: event.themeType)));
  }
}
