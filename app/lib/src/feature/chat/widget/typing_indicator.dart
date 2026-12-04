import 'dart:math' as math;

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:material_ui/material_ui.dart';

/// {@template typing_indicator}
/// Три пульсирующие точки: ответ ещё не начал печататься.
///
/// Все точки идут от одного [AnimationController] со сдвигом по фазе.
/// {@endtemplate}
class TypingIndicator extends StatefulWidget {
  /// {@macro typing_indicator}
  const TypingIndicator({super.key});

  static const double _dotSize = 8;

  static const double _spacing = 4;

  /// Высота строки, чтобы индикатор не сдвигал раскладку, когда
  /// его сменит текст
  static const double _height = 24;

  static const Duration _period = Duration(milliseconds: 1200);

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: TypingIndicator._period,
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colorScheme.onSurfaceVariant;

    return SizedBox(
      height: TypingIndicator._height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: TypingIndicator._spacing,
          children: [
            for (var i = 0; i < 3; i++) _dot(color, _phase(i)),
          ],
        ),
      ),
    );
  }

  /// Яркость точки [index] от 0 до 1: волна идёт слева направо
  double _phase(int index) {
    final t = (_controller.value - index / 6) % 1;
    return (math.sin(t * 2 * math.pi) + 1) / 2;
  }

  Widget _dot(Color color, double phase) => Transform.scale(
    scale: 0.7 + 0.3 * phase,
    child: Container(
      width: TypingIndicator._dotSize,
      height: TypingIndicator._dotSize,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.3 + 0.7 * phase),
        shape: BoxShape.circle,
      ),
    ),
  );
}
