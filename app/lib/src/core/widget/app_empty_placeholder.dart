import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:material_ui/material_ui.dart';

/// {@template empty_placeholder}
/// Заглушка для пустых скринов
/// {@endtemplate}
class EmptyPlaceholder extends StatelessWidget {
  /// {@macro empty_placeholder}
  const EmptyPlaceholder({super.key, this.text});

  final String? text;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      text ?? context.l10n.emptyText,
      textAlign: TextAlign.center,
      style: context.textTheme.bodyMedium?.copyWith(
        color: context.colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
