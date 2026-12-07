import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/answer_typing.dart';
import 'package:ai_chat/src/feature/chat/widget/answer_typing_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/message_actions.dart';
import 'package:ai_chat/src/feature/chat/widget/typing_indicator.dart';
import 'package:ai_chat/src/feature/chat/widget/typing_pacer.dart';
import 'package:flutter/scheduler.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

/// {@template assistant_message}
/// Ответ модели: markdown на всю ширину, без пузыря.
///
/// - до первого токена — [TypingIndicator];
/// - пока печатается — текст идёт с ровной скоростью ([TypingPacer]),
///   даже если сервер присылает его быстрее, и плавно проявляется
///   (`GptMarkdownAnimation.fade`). Сообщает [AnswerTyping], что печатается:
///   «Стоп» держится до конца печати и останавливает её там, где она есть —
///   ответ обрезается до показанного;
/// - завершённый — ряд действий под текстом, когда текст допечатан;
/// - остановленный или прерванный — серая подпись;
/// - упавший — текст ошибки и «Повторить», если текста ответа нет.
///
/// Печатается только ответ, который пришёл при открытом экране: ответ
/// из истории и текст, пришедший до создания виджета, показываются сразу.
/// Прерванный и упавший ответ тоже показывается целиком: ждать больше
/// нечего. Остановленный «Стопом» — уже обрезан до показанного.
/// {@endtemplate}
class AssistantMessage extends StatefulWidget {
  /// {@macro assistant_message}
  const AssistantMessage({required this.message, super.key});

  final ChatMessage message;

  @override
  State<AssistantMessage> createState() => _AssistantMessageState();
}

class _AssistantMessageState extends State<AssistantMessage>
    with SingleTickerProviderStateMixin {
  final TypingPacer _pacer = TypingPacer();

  late final Ticker _ticker = createTicker(_onTick);

  /// `elapsed` тикера на прошлом кадре. Тикер считает время с запуска,
  /// поэтому при каждом запуске сбрасывается
  Duration _lastElapsed = Duration.zero;

  AnswerTyping? _typing;

  /// Печать остановлена «Стопом». Bloc обрезает ответ до показанного,
  /// а токены, пришедшие до этого, не печатаются
  bool _frozen = false;

  @override
  void initState() {
    super.initState();
    // Новый ответ создаётся пустым и печатается с начала
    _pacer.snapTo(widget.message.content.length);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final typing = AnswerTypingScope.maybeOf(context);
    if (!identical(typing, _typing)) {
      _typing?.stopped(_freeze);
      _typing = typing;
    }
    _sync();
  }

  @override
  void didUpdateWidget(AssistantMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _typing?.stopped(_freeze);
    _ticker.dispose();
    super.dispose();
  }

  /// Печатать ли ответ в этом статусе, а не показывать сразу
  static bool _types(MessageStatus status) => switch (status) {
    MessageStatus.pending ||
    MessageStatus.streaming ||
    MessageStatus.complete => true,
    MessageStatus.cancelled ||
    MessageStatus.interrupted ||
    MessageStatus.failed => false,
  };

  /// Вызывается до `build`, поэтому без `setState`
  void _sync() {
    final length = widget.message.content.length;
    if (_frozen) {
      if (_pacer.shown > length) _pacer.snapTo(length);
      _reportTyping();
      return;
    }
    if (!_types(widget.message.status) ||
        MediaQuery.disableAnimationsOf(context)) {
      _pacer.snapTo(length);
    }
    if (_pacer.caughtUp(length)) {
      _pacer.snapTo(length);
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      unawaited(_ticker.start());
    }
    _reportTyping();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final behind = _pacer.tick(dt, widget.message.content.length);
    if (!behind) _ticker.stop();
    setState(() {});
    _reportTyping();
  }

  /// Тикер идёт, пока текст отстаёт от пришедшего
  void _reportTyping() =>
      _ticker.isActive ? _typing?.started(_freeze) : _typing?.stopped(_freeze);

  /// Останавливает печать на том, что уже на экране, и говорит, сколько
  /// это. Текст на экране не меняется: дальше он только обрезается до того же
  FrozenAnswer? _freeze() {
    final requestId = widget.message.requestId;
    if (!mounted || requestId == null) return null;
    final shown = _prefix(widget.message.content, _pacer.shown).length;
    _frozen = true;
    _pacer.snapTo(shown);
    if (_ticker.isActive) _ticker.stop();
    _reportTyping();
    return (requestId: requestId, shown: shown);
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final status = message.status;
    final content = message.content;
    final shown = _prefix(content, _pacer.shown);
    final isTyping = shown.length < content.length;
    final isWaiting =
        shown.isEmpty &&
        (status == MessageStatus.pending ||
            status == MessageStatus.streaming ||
            isTyping);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isWaiting) const TypingIndicator(),
          // Markdown строится одним и тем же виджетом во всех статусах:
          // когда печать заканчивается, он дорисовывает хвост, а не
          // пересоздаётся
          if (shown.isNotEmpty)
            _Markdown(
              text: shown,
              isStreaming: status == MessageStatus.streaming || isTyping,
            ),
          switch (status) {
            MessageStatus.pending ||
            MessageStatus.streaming => const SizedBox(),
            MessageStatus.complete =>
              isTyping ? const SizedBox() : MessageActions(text: content),
            MessageStatus.cancelled => _Caption(
              text: context.l10n.chatAnswerCancelled,
              copyText: content,
            ),
            MessageStatus.interrupted => _Caption(
              text: context.l10n.chatAnswerInterrupted,
              copyText: content,
            ),
            MessageStatus.failed => _Failure(message: message),
          },
        ],
      ),
    );
  }

  /// Первые [length] code unit'ов [text], не разрезая суррогатную пару:
  /// половина эмодзи нарисовалась бы битым символом
  static String _prefix(String text, int length) {
    if (length >= text.length) return text;
    var end = length;
    if (end > 0 && _isHighSurrogate(text.codeUnitAt(end - 1))) end++;
    return text.substring(0, end);
  }

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
}

class _Markdown extends StatelessWidget {
  const _Markdown({required this.text, required this.isStreaming});

  final String text;

  /// Будет ли текст ещё расти. Когда нет — хвост дорисовывается быстро
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return GptMarkdown(
      text,
      style: context.textTheme.bodyLarge,
      animation: GptMarkdownAnimation.fade,
      // Без `blockAnimation`: с ней gpt_markdown придерживает таблицу,
      // пока она растёт, и показывает её только целиком. Так таблица
      // появляется по строкам
      isStreaming: isStreaming,
      styleSheet: GptMarkdownStyleSheet(
        codeBlock: CodeBlockStyle(
          copyLabel: l10n.chatCopyCode,
          copiedLabel: l10n.copiedLabel,
        ),
      ),
    );
  }
}

/// Серая подпись под частичным ответом. Частичный текст тоже можно
/// скопировать
class _Caption extends StatelessWidget {
  const _Caption({required this.text, required this.copyText});

  final String text;

  final String copyText;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (copyText.isNotEmpty) MessageActions(text: copyText),
      Padding(
        padding: EdgeInsets.only(top: 4, left: copyText.isEmpty ? 0 : 4),
        child: Text(
          text,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}

/// Ошибка ответа. «Повторить» — только если ответ упал до первого токена:
/// иначе сервер уже сохранил вопрос, и повтор задублирует его в истории
class _Failure extends StatelessWidget {
  const _Failure({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final error = ChatException(message.errorType ?? ChatErrorType.unknown);
    final requestId = message.requestId;
    final canRetry = message.content.isEmpty && requestId != null;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: colorScheme.error,
              ),
              Flexible(
                child: Text(
                  error.localized(context),
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
          if (canRetry)
            TextButton.icon(
              onPressed: ChatScope.canSendOf(context, listen: true)
                  ? () => ChatScope.retry(context, requestId)
                  : null,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.l10n.actionRetry),
            ),
        ],
      ),
    );
  }
}
