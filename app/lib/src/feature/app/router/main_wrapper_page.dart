import 'package:ai_chat/src/feature/app/widget/app_listeners.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

@RoutePage()
class MainWrapperPage extends StatelessWidget implements AutoRouteWrapper {
  const MainWrapperPage({super.key});

  @override
  Widget wrappedRoute(BuildContext context) {
    return AppListeners(child: this);
  }

  @override
  Widget build(BuildContext context) {
    return const AutoRouter();
  }
}
