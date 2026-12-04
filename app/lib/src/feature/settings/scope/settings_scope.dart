import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/settings/bloc/settings_bloc.dart';
import 'package:ai_chat/src/feature/settings/enum/theme_type.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template settings_scope}
/// Локальные настройки приложения: пока только тема.
/// {@endtemplate}
class SettingsScope extends StatelessWidget {
  /// {@macro settings_scope}
  const SettingsScope({required this.child, super.key});

  final Widget child;

  static const BlocScope<SettingsEvent, SettingsState, SettingsBloc> _scope =
      BlocScope();

  // --- Data --- //

  static ScopeData<AppThemeType> get appThemeOf =>
      _scope.select((state) => state.data.themeType);

  // --- Methods --- //

  static UnaryScopeMethod<AppThemeType> get setTheme => _scope.unary(
    (context, theme) => SettingsEvent.setTheme(themeType: theme),
  );

  @override
  Widget build(BuildContext context) => BlocProvider<SettingsBloc>(
    create: (context) =>
        SettingsBloc(settingsRepository: context.repository.settings),
    child: child,
  );
}
