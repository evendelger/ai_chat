import 'package:ai_chat/src/feature/auth/scope/auth_scope.dart';
import 'package:ai_chat/src/feature/settings/scope/settings_scope.dart';
import 'package:ai_chat/src/feature/user/model/user.dart';
import 'package:flutter/material.dart';

/// {@template app_scope}
/// Scope для всего приложения
/// {@endtemplate}
class AppScope extends StatelessWidget {
  /// {@macro app_scope}
  const AppScope({
    required this.initialUser,
    required this.child,
    super.key,
  });

  final User? initialUser;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      child: AuthScope(initialUser: initialUser, child: child),
    );
  }
}
