import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/chat/model/chat_message.dart';
import 'package:ai_chat/src/feature/chat/model/message_ids.dart';
import 'package:ai_chat/src/feature/chat/model/message_role.dart';
import 'package:ai_chat/src/feature/chat/model/message_status.dart';
import 'package:ai_chat/src/feature/chat/scope/chat_scope.dart';
import 'package:ai_chat/src/feature/chat/widget/assistant_message.dart';
import 'package:ai_chat/src/feature/chat/widget/message_menu_sheet.dart';
import 'package:ai_chat/src/feature/chat/widget/scroll_to_bottom_button.dart';
import 'package:ai_chat/src/feature/chat/widget/user_bubble.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

/// {@template message_list}
/// Список сообщений открытого чата. Скролл по варианту B из `docs/PLAN.md`.
///
/// - Отправленный вопрос плавно уезжает к верху экрана, ответ печатается
///   под ним. Для этого вопрос, отправленный последним (якорь), и всё после
///   него — один элемент «последняя пара» не ниже экрана: пустое место под
///   коротким ответом даёт поставить вопрос к верху.
/// - Когда ответ дорастает до Composer, список идёт за новым текстом.
///   Пролистали вверх — перестаёт, вернулись к концу — снова идёт.
/// - Так же у конца чата список едет за клавиатурой и растущим Composer.
/// - Открытый из истории чат показывается с конца.
/// - «↓» появляется, когда конец чата ушёл ниже экрана.
///
/// [bottomInset] — высота, которую закрывают Composer и клавиатура. Отступ
/// на неё лежит внутри последнего элемента, а не в паддинге списка: тогда
/// переход к последнему элементу показывает его над Composer.
/// {@endtemplate}
class MessageList extends StatefulWidget {
  /// {@macro message_list}
  const MessageList({required this.bottomInset, super.key});

  final ValueListenable<double> bottomInset;

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList>
    with SingleTickerProviderStateMixin {
  static const Duration _scrollDuration = Duration(milliseconds: 350);

  static const Curve _scrollCurve = Curves.easeOutCubic;

  /// Сколько конца чата должно уйти под Composer, чтобы появилась «↓»
  static const double _scrollToBottomThreshold = 100;

  static const String _pairKeyPrefix = 'pair:';

  final _StickyScrollController _scrollController = _StickyScrollController();

  final ListController _listController = ListController();

  final ValueNotifier<bool> _showScrollToBottom = ValueNotifier(false);

  /// Вопрос, отправленный последним в этой сессии: с него начинается
  /// «последняя пара». id вопроса совпадает с серверным, поэтому якорь
  /// переживает перезагрузку истории после реконнекта
  String? _anchorId;

  /// Последнее значение `ChatScope.lastSentQuestionIdOf`. Новый вопрос —
  /// это смена значения, а не его наличие: после перезагрузки истории
  /// оно сбрасывается в `null`, а якорь остаётся
  String? _lastSentId;

  /// Открыт чат из истории: показать его с конца, когда она загрузится.
  /// Список, созданный без отправленного вопроса, всегда открыт из истории.
  /// История может успеть загрузиться и до первого кадра списка
  bool _jumpToEndPending = true;

  /// Прокрутка к концу списка: вопроса к верху или по «↓».
  ///
  /// Своя, а не `ListController.animateToItem`: тот не освобождает свой
  /// `AnimationController`, и если список закроют посреди прокрутки,
  /// тикер останется активным. Цель — конец списка: вопрос-якорь у верха
  /// и есть конец, потому что «последняя пара» не ниже экрана. Цель
  /// пересчитывается на каждом тике, поэтому высоты, которые уточняются
  /// по ходу прокрутки, и закрывающаяся клавиатура не дают рывка в конце
  late final AnimationController _scrollAnimation =
      AnimationController(
          vsync: this,
          duration: _scrollDuration,
        )
        ..addListener(_onScrollAnimationTick)
        ..addStatusListener((status) {
          if (status.isCompleted) _scrollController.followsEnd = true;
        });

  /// Позиция, с которой началась [_scrollAnimation]
  double _scrollStart = 0;

  @override
  void dispose() {
    _scrollAnimation.dispose();
    _scrollController.dispose();
    _listController.dispose();
    _showScrollToBottom.dispose();
    super.dispose();
  }

  bool get _isAttached =>
      mounted && _listController.isAttached && _scrollController.hasClients;

  /// Состояние чата, от которого зависит скролл. Вызывается из `build`:
  /// якорь нужен уже в этой раскладке, а прокрутка — после неё
  void _sync({
    required MessageIds ids,
    required String? lastSentId,
    required bool isLoadingHistory,
  }) {
    // Открыт другой чат: сообщения сброшены, якоря в нём нет
    if (ids.isEmpty) {
      _anchorId = null;
      _jumpToEndPending = true;
      _showScrollToBottom.value = false;
    }

    // Новый вопрос: отправка, подсказка или «Повторить»
    if (lastSentId != _lastSentId) {
      _lastSentId = lastSentId;
      if (lastSentId != null && lastSentId != _anchorId) {
        _anchorId = lastSentId;
        _jumpToEndPending = false;
        // Новая пара удлиняет список уже в этой раскладке. Следование
        // за концом поставило бы вопрос к верху рывком, без анимации
        _scrollController.followsEnd = false;
        WidgetsBinding.instance.addPostFrameCallback((_) => _animateToEnd());
      }
    }

    if (_jumpToEndPending && !isLoadingHistory && ids.isNotEmpty) {
      _jumpToEndPending = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd());
    }
  }

  int _anchorIndex(MessageIds ids) =>
      _anchorId == null ? -1 : ids.indexOf(_anchorId!);

  int _itemCount(MessageIds ids, int anchorIndex) =>
      anchorIndex >= 0 ? anchorIndex + 1 : ids.length;

  void _jumpToEnd() {
    if (!_isAttached || _listController.numberOfItems == 0) return;
    _listController.jumpToItem(
      index: _listController.numberOfItems - 1,
      scrollController: _scrollController,
      alignment: 1,
    );
  }

  /// Пока идёт прокрутка, список не следует за концом: она сама едет
  /// к нему, а следование оборвало бы её рывком
  void _animateToEnd() {
    if (!_isAttached) {
      _scrollController.followsEnd = true;
      return;
    }
    _scrollController.followsEnd = false;
    _scrollStart = _scrollController.position.pixels;
    _scrollAnimation.forward(from: 0);
  }

  void _stopScrollAnimation() {
    _scrollAnimation.stop();
    _scrollController.followsEnd = true;
  }

  void _onScrollAnimationTick() {
    if (!_scrollController.hasClients) {
      _stopScrollAnimation();
      return;
    }
    final position = _scrollController.position;
    final t = _scrollCurve.transform(_scrollAnimation.value);
    position.jumpTo(lerpDouble(_scrollStart, position.maxScrollExtent, t)!);
  }

  /// Скролл и изменение размеров контента без скролла: ответ, который
  /// растёт ниже экрана, тоже показывает «↓»
  bool _onScrollMetrics(Notification notification) {
    // Пользователь взялся за список — прокрутка уступает ему
    if (notification case ScrollStartNotification(
      depth: 0,
      dragDetails: _?,
    )) {
      _stopScrollAnimation();
    }

    final metrics = switch (notification) {
      ScrollMetricsNotification(:final metrics, depth: 0) => metrics,
      ScrollNotification(:final metrics, depth: 0) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.vertical) {
      _showScrollToBottom.value =
          metrics.extentAfter > _scrollToBottomThreshold;
    }
    return false;
  }

  void _retryHistory() => ChatScope.open(
    context,
    chatId: ChatScope.chatIdOf(context),
    title: ChatScope.titleOf(context),
  );

  @override
  Widget build(BuildContext context) {
    final ids = ChatScope.messageIdsOf(context, listen: true);
    final chatId = ChatScope.chatIdOf(context, listen: true);
    final isLoadingHistory = ChatScope.isLoadingHistoryOf(
      context,
      listen: true,
    );
    _sync(
      ids: ids,
      lastSentId: ChatScope.lastSentQuestionIdOf(context, listen: true),
      isLoadingHistory: isLoadingHistory,
    );

    if (ids.isEmpty) {
      // Открыт новый чат: у него нет истории, и список уходит в
      // `AnimatedSwitcher` под приветствие. Без этого на время перехода
      // мелькнула бы ошибка загрузки истории
      if (chatId == null) {
        return const SizedBox.shrink();
      }

      return ValueListenableBuilder<double>(
        valueListenable: widget.bottomInset,
        builder: (context, inset, child) => Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: child,
        ),
        child: isLoadingHistory
            ? const AppLoader()
            : AppErrorPlaceholder(
                isCompact: true,
                message: context.l10n.chatErrorGetMessages,
                onRetry: _retryHistory,
              ),
      );
    }

    final keyboard = KeyboardScope.of(context);
    final anchorIndex = _anchorIndex(ids);
    final itemCount = _itemCount(ids, anchorIndex);

    return KeyboardDismissRegion(
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            NotificationListener<Notification>(
              onNotification: _onScrollMetrics,
              child: ValueListenableBuilder<bool>(
                valueListenable: keyboard.interactiveDismissSupported,
                builder: (context, interactiveDismiss, _) => CustomScrollView(
                  controller: _scrollController,
                  physics: KeyboardHoldScrollPhysics(
                    keyboard: keyboard,
                    parent: const AlwaysScrollableScrollPhysics(),
                  ),
                  // Где клавиатура не тянется за пальцем, драг её закрывает
                  keyboardDismissBehavior: interactiveDismiss
                      ? ScrollViewKeyboardDismissBehavior.manual
                      : ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: UIConfig.kListPadding,
                      ),
                      sliver: SuperSliverList.builder(
                        listController: _listController,
                        itemCount: itemCount,
                        findChildIndexCallback: (key) =>
                            _findIndex(key, ids, anchorIndex),
                        itemBuilder: (context, index) => _buildItem(
                          index: index,
                          ids: ids,
                          anchorIndex: anchorIndex,
                          isLast: index == itemCount - 1,
                          viewportHeight: constraints.maxHeight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ValueListenableBuilder<double>(
              valueListenable: widget.bottomInset,
              builder: (context, inset, child) => Positioned(
                left: 0,
                right: 0,
                bottom: inset + UIConfig.kListPadding,
                child: child!,
              ),
              child: Center(
                child: ScrollToBottomButton(
                  visible: _showScrollToBottom,
                  onPressed: _animateToEnd,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItem({
    required int index,
    required MessageIds ids,
    required int anchorIndex,
    required bool isLast,
    required double viewportHeight,
  }) {
    if (index == anchorIndex) {
      return _LastPair(
        key: ValueKey<String>('$_pairKeyPrefix${ids[index]}'),
        ids: ids.ids.sublist(index),
        firstIndex: index,
        minHeight: viewportHeight,
        bottomInset: widget.bottomInset,
      );
    }

    final id = ids[index];
    return _BottomPadding(
      key: ValueKey<String>(id),
      enabled: isLast,
      bottomInset: widget.bottomInset,
      child: _MessageItem(id: id, isFirst: index == 0),
    );
  }

  /// Индекс элемента по ключу: сообщения не пересоздаются, когда список
  /// растёт или «последняя пара» распадается на отдельные сообщения
  int? _findIndex(Key key, MessageIds ids, int anchorIndex) {
    if (key is! ValueKey<String>) return null;
    final value = key.value;
    if (value.startsWith(_pairKeyPrefix)) {
      return anchorIndex >= 0 &&
              value.substring(_pairKeyPrefix.length) == ids[anchorIndex]
          ? anchorIndex
          : null;
    }
    final index = ids.indexOf(value);
    if (index < 0 || (anchorIndex >= 0 && index >= anchorIndex)) return null;
    return index;
  }
}

/// «Последняя пара»: вопрос-якорь и всё после него, не ниже экрана.
///
/// Когда вопрос стоит у верха, пара занимает весь экран, и это же — конец
/// списка. Пока закрывается клавиатура, отступ внутри пары уменьшается,
/// а высота пары не меняется, поэтому цель прокрутки не прыгает
class _LastPair extends StatelessWidget {
  const _LastPair({
    required this.ids,
    required this.firstIndex,
    required this.minHeight,
    required this.bottomInset,
    super.key,
  });

  final List<String> ids;

  /// Индекс первого сообщения пары в чате
  final int firstIndex;

  final double minHeight;

  final ValueListenable<double> bottomInset;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: minHeight),
    child: _BottomPadding(
      enabled: true,
      bottomInset: bottomInset,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, id) in ids.indexed)
            _MessageItem(
              key: ValueKey<String>(id),
              id: id,
              isFirst: firstIndex + i == 0,
            ),
        ],
      ),
    ),
  );
}

/// Отступ под последним элементом на высоту Composer и клавиатуры.
///
/// Есть у каждого элемента, а не только у последнего: так элемент,
/// переставший быть последним, не пересоздаётся
class _BottomPadding extends StatelessWidget {
  const _BottomPadding({
    required this.enabled,
    required this.bottomInset,
    required this.child,
    super.key,
  });

  final bool enabled;

  final ValueListenable<double> bottomInset;

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: bottomInset,
    builder: (context, inset, child) => Padding(
      padding: EdgeInsets.only(
        bottom: enabled ? UIConfig.kListPadding + inset : 0,
      ),
      child: child,
    ),
    child: child,
  );
}

class _MessageItem extends StatelessWidget {
  const _MessageItem({required this.id, required this.isFirst, super.key});

  final String id;

  final bool isFirst;

  /// Отступ над вопросом больше, чем над ответом: пары вопрос–ответ
  /// читаются отдельно
  static const double _gapBeforeQuestion = 24;

  static const double _gapBeforeAnswer = 12;

  @override
  Widget build(BuildContext context) {
    final message = ChatScope.messageOf(context, id, listen: true);
    if (message == null) return const SizedBox.shrink();

    final isUser = message.role == MessageRole.user;
    final gap = isFirst
        ? UIConfig.kListPadding
        : isUser
        ? _gapBeforeQuestion
        : _gapBeforeAnswer;

    return Padding(
      padding: EdgeInsets.only(top: gap),
      // Есть всегда, меняется только обработчик: иначе по `done` ответ
      // пересоздался бы и не допечатал хвост. Тап засчитывается только по
      // самому сообщению, пустое место слева от вопроса меню не открывает
      child: GestureDetector(
        onLongPress: _canCopy(message)
            ? () => unawaited(
                MessageMenuSheet.show(context, text: message.content),
              )
            : null,
        child: isUser
            ? UserBubble(text: message.content)
            : AssistantMessage(message: message),
      ),
    );
  }

  /// Ответ копируется, когда допечатан сервером: частичный текст ещё
  /// растёт. Остановленный и прерванный ответ уже не изменится
  static bool _canCopy(ChatMessage message) =>
      message.content.isNotEmpty &&
      switch (message.status) {
        MessageStatus.pending || MessageStatus.streaming => false,
        MessageStatus.complete ||
        MessageStatus.cancelled ||
        MessageStatus.interrupted ||
        MessageStatus.failed => true,
      };
}

/// [ScrollController], который держит список у конца: если перед
/// раскладкой список стоял у конца, после неё он тоже у конца.
///
/// Так список идёт за печатающимся ответом, клавиатурой и Composer. Сдвиг
/// делается в раскладке, а не после кадра: иначе список отставал бы на кадр.
/// Пролистали от конца — следование само выключается до возврата к концу
final class _StickyScrollController extends ScrollController {
  /// Насколько можно не дотянуть до конца, чтобы считаться у конца
  static const double atEndTolerance = 8;

  /// Следовать за концом. Выключается на время программной прокрутки
  bool followsEnd = true;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _StickyScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _StickyScrollPosition extends ScrollPositionWithSingleContext {
  _StickyScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  final _StickyScrollController controller;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    // Только когда изменился контент: раскладка идёт и на каждом кадре
    // скролла, и иначе позицию возвращало бы к концу посреди жеста —
    // на iOS это гасило бы баунс у конца
    final contentChanged =
        hasContentDimensions &&
        (maxScrollExtent - this.maxScrollExtent).abs() >
            precisionErrorTolerance;
    if (controller.followsEnd && hasPixels && contentChanged) {
      // Сравнение с прежним концом: где список стоял до этой раскладки.
      // По модулю: оттянутый за конец (баунс) список не у конца, и
      // растущий ответ не сбрасывает оттяжку рывком
      final wasAtEnd =
          (this.maxScrollExtent - pixels).abs() <=
          _StickyScrollController.atEndTolerance;
      final end = math.max(minScrollExtent, maxScrollExtent);
      if (wasAtEnd && (pixels - end).abs() > precisionErrorTolerance) {
        correctPixels(end);
        super.applyContentDimensions(minScrollExtent, maxScrollExtent);
        // Раскладка повторится с новой позицией
        return false;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
