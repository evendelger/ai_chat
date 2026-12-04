import 'package:ai_chat/src/core/router/router.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/app/widget/app_bottom_nav_bar.dart';
import 'package:ai_chat/src/feature/chats/widget/chats_drawer.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

/// {@template main_screen}
/// Главный экран — оболочка с табами и боковым меню чатов.
///
/// Меню сдвигает вкладки целиком. `app` собирает фичи, поэтому только здесь
/// разрешён импорт виджета другой фичи ([ChatsDrawer]).
///
/// Порядок роутов в [_tabs] должен совпадать с порядком элементов
/// в `AppBottomNavBar.items`.
/// {@endtemplate}
@RoutePage()
class MainShell extends StatelessWidget {
  /// {@macro main_screen}
  const MainShell({super.key});

  /// Вкладки приложения
  static const List<PageRouteInfo<void>> _tabs = [
    ChatRoute(),
    // Новая вкладка добавляется сюда и в `AppBottomNavBar.items`
  ];

  @override
  Widget build(BuildContext context) {
    final tabs = AutoTabsRouter(
      routes: _tabs,
      builder: (context, child) {
        final tabsRouter = AutoTabsRouter.of(context);

        return Scaffold(
          extendBody: true,
          // Под клавиатуру подстраивается каждая вкладка сама. Чат не
          // ужимается, а двигает Composer за клавиатурой (`KeyboardScope`)
          resizeToAvoidBottomInset: false,
          // Панель навигации не нужна, пока вкладка одна
          bottomNavigationBar: _tabs.length > 1
              ? AppBottomNavBar(tabsRouter: tabsRouter)
              : null,
          body: child,
        );
      },
    );

    return AppSideMenu(menu: const ChatsDrawer(), child: tabs);
  }
}
