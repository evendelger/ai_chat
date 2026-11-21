import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// {@template app_size_reporter}
/// Сообщает размер [child] после каждой раскладки, в которой он изменился.
///
/// [onChanged] вызывается после кадра: менять состояние во время раскладки
/// нельзя. Поэтому зависимые от размера виджеты получают его на кадр позже.
/// {@endtemplate}
class AppSizeReporter extends SingleChildRenderObjectWidget {
  /// {@macro app_size_reporter}
  const AppSizeReporter({
    required this.onChanged,
    required Widget super.child,
    super.key,
  });

  final ValueChanged<Size> onChanged;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderObject renderObject,
  ) {
    (renderObject as _RenderSizeReporter).onChanged = onChanged;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onChanged);

  ValueChanged<Size> onChanged;

  Size? _reported;

  @override
  void performLayout() {
    super.performLayout();

    final size = this.size;
    if (size == _reported) return;
    _reported = size;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached) onChanged(size);
    });
  }
}
