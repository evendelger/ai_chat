import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// {@template scroll_to_bottom_button}
/// Круглая кнопка «↓»: прокрутить к концу чата.
///
/// Появляется и прячется с анимацией по [visible]. Спрятанная кнопка
/// не ловит тапы.
/// {@endtemplate}
class ScrollToBottomButton extends StatelessWidget {
  /// {@macro scroll_to_bottom_button}
  const ScrollToBottomButton({
    required this.visible,
    required this.onPressed,
    super.key,
  });

  final ValueListenable<bool> visible;

  final VoidCallback onPressed;

  static const double _size = 36;

  static const Duration _duration = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;

    return ValueListenableBuilder<bool>(
      valueListenable: visible,
      builder: (context, visible, child) => IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: _duration,
          child: AnimatedScale(
            scale: visible ? 1 : 0.8,
            duration: _duration,
            curve: Curves.easeOutCubic,
            child: child,
          ),
        ),
      ),
      child: IconButton(
        tooltip: context.l10n.chatScrollToBottom,
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_downward_rounded, size: 20),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(_size),
          minimumSize: const Size.square(_size),
          padding: EdgeInsets.zero,
          shape: CircleBorder(side: BorderSide(color: colorScheme.outline)),
          backgroundColor: colorScheme.surface,
          foregroundColor: colorScheme.onSurface,
          elevation: 2,
          shadowColor: colorScheme.shadow,
        ),
      ),
    );
  }
}
