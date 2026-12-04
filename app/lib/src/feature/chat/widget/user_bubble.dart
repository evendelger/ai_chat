import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:material_ui/material_ui.dart';

/// {@template user_bubble}
/// Вопрос пользователя: пузырь справа, не шире 80% ширины списка.
/// {@endtemplate}
class UserBubble extends StatelessWidget {
  /// {@macro user_bubble}
  const UserBubble({required this.text, super.key});

  final String text;

  static const double _maxWidthFactor = 0.8;

  static const double _radius = 20;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: constraints.maxWidth * _maxWidthFactor,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(_radius),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(text, style: context.textTheme.bodyLarge),
          ),
        ),
      ),
    ),
  );
}
