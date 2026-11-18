import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

/// {@template main_wrapper_page}
/// Обёртка ветки главного экрана с табами. Сюда добавляются scope и
/// слушатели, общие для табов (`AutoRouteWrapper.wrappedRoute`).
/// {@endtemplate}
@RoutePage()
class MainWrapperPage extends StatelessWidget {
  /// {@macro main_wrapper_page}
  const MainWrapperPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AutoRouter();
  }
}
