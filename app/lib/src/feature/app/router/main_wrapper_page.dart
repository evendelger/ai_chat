import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chats/scope/chats_scope.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

/// {@template main_wrapper_page}
/// Обёртка ветки главного экрана с табами. Сюда добавляются scope и
/// слушатели, общие для табов (`AutoRouteWrapper.wrappedRoute`).
///
/// [ChatsScope] и [ChatScope] общие: боковое меню со списком чатов
/// открывает чат в том же [ChatScope].
/// {@endtemplate}
@RoutePage()
class MainWrapperPage extends StatelessWidget {
  /// {@macro main_wrapper_page}
  const MainWrapperPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ChatsScope(child: ChatScope(child: AutoRouter()));
  }
}
