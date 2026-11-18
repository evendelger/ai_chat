import 'package:ai_chat/src/core/router/router.dart';
import 'package:auto_route/auto_route.dart';

/// {@template chat_routes}
/// Роуты для вкладки чата
/// {@endtemplate}
abstract final class ChatRoutes {
  /// Путь роута экрана чата
  static const String _chatPath = 'chat';

  /// Роуты-табы (дети MainRoute/AutoTabsRouter)
  static List<AutoRoute> get tabRoutes => [
    AutoRoute(
      path: _chatPath,
      page: ChatRoute.page,
    ),
  ];
}
