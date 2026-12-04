import 'dart:async';
import 'dart:math' as math;

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template app_side_menu}
/// Боковое меню, которое сдвигает контент вправо, как в ChatGPT.
///
/// Открывается свайпом вправо по всему контенту и через
/// `AppSideMenu.of(context).open()`. Закрывается свайпом влево, тапом по
/// затемнённому контенту и системной кнопкой «Назад».
///
/// Горизонтальный скролл внутри контента (блоки кода) выигрывает жест у
/// меню: его распознаватель глубже и первым проходит порог сдвига.
/// {@endtemplate}
class AppSideMenu extends StatefulWidget {
  /// {@macro app_side_menu}
  const AppSideMenu({required this.menu, required this.child, super.key});

  /// Содержимое меню
  final Widget menu;

  /// Контент, который сдвигается при открытии меню
  final Widget child;

  /// Доля ширины экрана под меню
  static const double widthFactor = 0.85;

  /// Ширина меню не больше этой: на планшете 85% экрана — слишком много
  static const double maxWidth = 400;

  /// Ближайшее меню выше по дереву
  static AppSideMenuController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'AppSideMenu не найден в контексте');
    return controller!;
  }

  /// Ближайшее меню выше по дереву или `null`, если меню нет
  static AppSideMenuController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AppSideMenuScope>()?.controller;

  @override
  State<AppSideMenu> createState() => _AppSideMenuState();
}

/// Управление [AppSideMenu]
abstract interface class AppSideMenuController {
  /// Меню открыто или открывается. Становится `true` в момент решения
  /// открыть меню, ещё до конца анимации
  ValueListenable<bool> get isOpen;

  /// Открыть меню
  void open();

  /// Закрыть меню
  void close();
}

class _AppSideMenuState extends State<AppSideMenu>
    with SingleTickerProviderStateMixin
    implements AppSideMenuController {
  late final AnimationController _controller = AnimationController(
    vsync: this,
  );

  final ValueNotifier<bool> _isOpen = ValueNotifier(false);

  /// Ширина меню из последней раскладки, нужна жесту
  double _menuWidth = 1;

  @override
  ValueListenable<bool> get isOpen => _isOpen;

  @override
  void open() => _settle(open: true);

  @override
  void close() => _settle(open: false);

  /// Довести меню до открытого или закрытого состояния.
  ///
  /// [velocity] — скорость пальца в долях ширины меню в секунду
  void _settle({required bool open, double velocity = 0}) {
    if (open && !_isOpen.value) {
      unawaited(HapticFeedback.selectionClick());
      FocusManager.instance.primaryFocus?.unfocus();
    }
    _isOpen.value = open;

    // Пружина, а не кривая: скорость пальца переходит в анимацию без рывка
    unawaited(
      _controller.fling(
        velocity: open ? math.max(velocity, 1) : math.min(velocity, -1),
      ),
    );
  }

  void _onDragStart(DragStartDetails details) {
    _controller.stop();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _controller.value += (details.primaryDelta ?? 0) / _menuWidth;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() >= kMinFlingVelocity) {
      _settle(open: velocity > 0, velocity: velocity / _menuWidth);
    } else {
      _settle(open: _controller.value >= 0.5);
    }
  }

  void _onDragCancel() => _settle(open: _controller.value >= 0.5);

  @override
  void dispose() {
    _controller.dispose();
    _isOpen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;

    // Собраны вне AnimatedBuilder: на кадрах анимации это те же экземпляры,
    // поэтому меню и контент не перестраиваются, а их слои только сдвигаются
    final menu = RepaintBoundary(child: Material(child: widget.menu));
    final content = RepaintBoundary(child: widget.child);

    return _AppSideMenuScope(
      controller: this,
      child: ValueListenableBuilder(
        valueListenable: _isOpen,
        builder: (context, isOpen, child) => PopScope(
          canPop: !isOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) close();
          },
          child: child!,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            _menuWidth = math.min(
              width * AppSideMenu.widthFactor,
              AppSideMenu.maxWidth,
            );

            return GestureDetector(
              onHorizontalDragStart: _onDragStart,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: _onDragCancel,
              child: AnimatedBuilder(
                // isOpen — для семантики: меню может открыться и без
                // анимации, если палец довёл его до конца
                animation: Listenable.merge([_controller, _isOpen]),
                builder: (context, _) {
                  final value = _controller.value;
                  final isHidden = value == 0;

                  return Stack(
                    children: [
                      Positioned(
                        left: (value - 1) * _menuWidth,
                        top: 0,
                        bottom: 0,
                        width: _menuWidth,
                        child: Offstage(
                          offstage: isHidden,
                          child: TickerMode(
                            enabled: !isHidden,
                            child: ExcludeSemantics(
                              excluding: !_isOpen.value,
                              child: menu,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: value * _menuWidth,
                        top: 0,
                        bottom: 0,
                        width: width,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ExcludeSemantics(
                              excluding: _isOpen.value,
                              child: content,
                            ),
                            if (!isHidden)
                              Semantics(
                                label: context
                                    .materialLocalizations
                                    .modalBarrierDismissLabel,
                                onTap: close,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: close,
                                  child: ColoredBox(
                                    color: colorScheme.scrim.withValues(
                                      alpha: _scrimOpacity * value,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  static const double _scrimOpacity = 0.2;
}

class _AppSideMenuScope extends InheritedWidget {
  const _AppSideMenuScope({required this.controller, required super.child});

  final AppSideMenuController controller;

  @override
  bool updateShouldNotify(_AppSideMenuScope oldWidget) =>
      !identical(controller, oldWidget.controller);
}
