import 'package:ai_chat/src/feature/chat/widget/answer_typing.dart';
import 'package:material_ui/material_ui.dart';

/// {@template answer_typing_scope}
/// Даёт [AnswerTyping] ответам и Composer экрана чата.
/// {@endtemplate}
class AnswerTypingScope extends InheritedNotifier<AnswerTyping> {
  /// {@macro answer_typing_scope}
  const AnswerTypingScope({
    required AnswerTyping typing,
    required super.child,
    super.key,
  }) : super(notifier: typing);

  /// [AnswerTyping] экрана или `null` вне экрана чата. С `listen: true`
  /// виджет перестраивается, когда печать начинается и кончается
  static AnswerTyping? maybeOf(BuildContext context, {bool listen = false}) =>
      listen
      ? context
            .dependOnInheritedWidgetOfExactType<AnswerTypingScope>()
            ?.notifier
      : context.getInheritedWidgetOfExactType<AnswerTypingScope>()?.notifier;
}
