import 'package:ai_chat/src/feature/settings/scope/settings_scope.dart';
import 'package:material_ui/material_ui.dart';

/// {@template app_scope}
/// Scope для всего приложения
/// {@endtemplate}
class AppScope extends StatelessWidget {
  /// {@macro app_scope}
  const AppScope({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SettingsScope(child: child);
  }
}
