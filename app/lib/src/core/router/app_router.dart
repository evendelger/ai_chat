import 'package:ai_chat/src/feature/app/router/app_routes.dart';
import 'package:ai_chat/src/feature/auth/router/auth_routes.dart';
import 'package:auto_route/auto_route.dart';

@AutoRouterConfig(
  replaceInRouteName: 'Screen|Page|Shell|Sheet,Route',
)
class AppRouter extends RootStackRouter {
  @override
  RouteType get defaultRouteType => const RouteType.cupertino();

  @override
  List<AutoRoute> get routes => [
    ...AuthRoutes.routes,

    const AppRoutes().root,
  ];
}
