import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Ответ, остановленный посреди печати: запрос и сколько code unit'ов
/// его текста показано
typedef FrozenAnswer = ({String requestId, int shown});

/// {@template answer_typing}
/// Допечатывается ли ответ модели на экране.
///
/// Ответ печатается с ровной скоростью (`TypingPacer`), а быстрая модель
/// присылает его целиком за пару секунд: генерация на сервере кончается
/// раньше, чем печать на экране. Пока ответ допечатывается, «Стоп» остаётся
/// и останавливает печать там, где она есть: [freeze] говорит, сколько
/// ответа показано, и ответ обрезается до этого.
///
/// Печатающийся ответ сообщает о себе через [started] / [stopped].
/// {@endtemplate}
final class AnswerTyping extends ChangeNotifier {
  /// {@macro answer_typing}
  AnswerTyping();

  /// Останавливает печатающийся ответ. Заодно и метка ответа:
  /// tear-off одного метода одного объекта равны
  FrozenAnswer? Function()? _freeze;

  bool _disposed = false;

  /// Ответ ещё печатается
  bool get isTyping => _freeze != null;

  /// Ответ начал печататься; [freeze] останавливает печать
  void started(FrozenAnswer? Function() freeze) {
    if (_freeze == freeze) return;
    _freeze = freeze;
    _notify();
  }

  /// Ответ с [freeze] допечатан, остановлен или убран с экрана
  void stopped(FrozenAnswer? Function() freeze) {
    if (_freeze != freeze) return;
    _freeze = null;
    _notify();
  }

  /// Остановить печатающийся ответ там, где он есть. `null` — ничего
  /// не печатается
  FrozenAnswer? freeze() => _freeze?.call();

  /// Печать начинается и кончается и посреди кадра — по новому тексту
  /// или статусу сообщения, при удалении виджета. Перестраивать слушателей
  /// тогда нельзя, и они узнают об этом после кадра
  void _notify() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      notifyListeners();
      return;
    }
    scheduler.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
