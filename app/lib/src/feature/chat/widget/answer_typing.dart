import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// {@template answer_typing}
/// Допечатывается ли ответ модели на экране.
///
/// Ответ печатается с ровной скоростью (`TypingPacer`), а быстрая модель
/// присылает его целиком за пару секунд: генерация на сервере кончается
/// раньше, чем печать на экране. Пока ответ допечатывается, «Стоп» остаётся
/// и показывает остаток сразу — как при отмене посреди стрима.
///
/// Печатающийся ответ сообщает о себе через [started] / [stopped].
/// {@endtemplate}
final class AnswerTyping extends ChangeNotifier {
  /// {@macro answer_typing}
  AnswerTyping();

  /// Показывает печатающийся ответ целиком. Заодно и метка ответа:
  /// tear-off одного метода одного объекта равны
  VoidCallback? _finish;

  bool _disposed = false;

  /// Ответ ещё печатается
  bool get isTyping => _finish != null;

  /// Ответ начал печататься; [finish] показывает его целиком
  void started(VoidCallback finish) {
    if (_finish == finish) return;
    _finish = finish;
    _notify();
  }

  /// Ответ с [finish] допечатан или убран с экрана
  void stopped(VoidCallback finish) {
    if (_finish != finish) return;
    _finish = null;
    _notify();
  }

  /// Показать печатающийся ответ целиком
  void finish() => _finish?.call();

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
