import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// {@template welcome_view}
/// Приветствие нового чата: логотип и «Чем могу помочь?».
///
/// Стоит по центру области над Composer и вместе с ней поднимается
/// за клавиатурой. [bottomInset] — высота, которую закрывают Composer
/// и клавиатура. Подсказки лежат над Composer, см. `PromptSuggestions`.
/// {@endtemplate}
class WelcomeView extends StatelessWidget {
  /// {@macro welcome_view}
  const WelcomeView({required this.bottomInset, super.key});

  final ValueListenable<double> bottomInset;

  static const double _logoSize = 56;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: UIConfig.kSidePadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          const SizedBox.square(dimension: _logoSize, child: AppLogo()),
          Text(
            context.l10n.chatWelcomeTitle,
            textAlign: TextAlign.center,
            style: context.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    // Тап мимо поля ввода закрывает клавиатуру
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ValueListenableBuilder<double>(
        valueListenable: bottomInset,
        builder: (context, inset, child) => Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: child,
        ),
        child: Center(child: SingleChildScrollView(child: content)),
      ),
    );
  }
}
