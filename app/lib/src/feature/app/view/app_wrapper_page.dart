import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

/// {@template app_wrapper_page}
/// Корневая обёртка приложения. Сюда добавляются scope, которые нужны всем
/// веткам роутов (`AutoRouteWrapper.wrappedRoute`).
/// {@endtemplate}
@RoutePage()
class AppWrapperPage extends StatelessWidget {
  /// {@macro app_wrapper_page}
  const AppWrapperPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AutoRouter();
  }
}
