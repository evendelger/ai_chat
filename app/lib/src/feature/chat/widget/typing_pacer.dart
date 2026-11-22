import 'dart:math' as math;

/// {@template typing_pacer}
/// Темп, с которым печатается ответ: сколько символов пришедшего текста
/// уже показано.
///
/// Сервер присылает текст пачками и неровно: то пауза, то сразу абзац.
/// Если показывать его как пришёл, текст прыгает. Здесь он печатается
/// с почти постоянной скоростью, независимо от того, как быстро приходит:
///
/// - пока отставание небольшое — [minCharsPerSecond];
/// - если текст приходит быстрее, скорость растёт, чтобы отставание
///   не превышало [targetLagSeconds], но не выше [maxCharsPerSecond].
///   Очень быстрый ответ допечатывается после конца стрима;
/// - скорость меняется плавно, за [speedSmoothingSeconds], а не скачком
///   на каждую пачку.
///
/// Без Flutter: тикер и `setState` — у виджета, а здесь только счёт,
/// который можно проверить без кадров.
/// {@endtemplate}
final class TypingPacer {
  /// {@macro typing_pacer}
  TypingPacer();

  /// Базовая скорость, символов в секунду
  static const double minCharsPerSecond = 60;

  /// Предел скорости, когда текст приходит быстрее базовой
  static const double maxCharsPerSecond = 200;

  /// На сколько секунд печать может отстать, прежде чем ускориться
  static const double targetLagSeconds = 2;

  /// За сколько скорость подстраивается под новое отставание
  static const double speedSmoothingSeconds = 0.3;

  double _shown = 0;

  double _speed = minCharsPerSecond;

  /// Сколько символов показано
  int get shown => _shown.floor();

  /// Показать сразу первые [length] символов
  void snapTo(int length) => _shown = length.toDouble();

  /// Показан ли весь текст длиной [length]
  bool caughtUp(int length) => _shown >= length;

  /// Сдвигает печать на [dt] секунд к [length] символам.
  ///
  /// Возвращает `false`, когда текст показан целиком: тикер можно
  /// останавливать до следующей пачки
  bool tick(double dt, int length) {
    final target = length.toDouble();
    // Текст стал короче — его заменили, а не дописали
    if (_shown >= target) {
      _shown = target;
      return false;
    }

    final backlog = target - _shown;
    final desired = (backlog / targetLagSeconds).clamp(
      minCharsPerSecond,
      maxCharsPerSecond,
    );
    final k = 1 - math.exp(-dt / speedSmoothingSeconds);
    _speed += (desired - _speed) * k;

    _shown = math.min(target, _shown + _speed * dt);
    return _shown < target;
  }
}
