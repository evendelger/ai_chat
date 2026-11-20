import 'dart:math';

/// {@template backoff}
/// Задержка перед повторной попыткой: экспоненциальный рост с потолком
/// и случайным разбросом ±20% (jitter).
///
/// Jitter нужен, чтобы после рестарта сервера клиенты не возвращались
/// одновременно, волнами на 1-й, 2-й, 4-й секунде.
///
/// Состояния нет: номер попытки хранит вызывающий код.
/// {@endtemplate}
final class Backoff {
  /// {@macro backoff}
  Backoff({
    required this._initial,
    required this._max,
    this._random,
  });

  /// Базовая задержка
  final Duration _initial;

  /// Максимальная задержка
  final Duration _max;

  /// Instance `Random` для детерминированности
  final Random? _random;

  /// Задержка для попытки [retryCount] (с нуля)
  Duration next({required int retryCount}) {
    // Экспоненциальный рост: 1s, 2s, 4s, 8s, 16s...
    // Степень ограничена: pow(2, 63) в 64-битном int отрицательный,
    // pow(2, 64) — ноль, и задержка стала бы нулевой
    final milliseconds = min(
      pow(2, min(retryCount, 10)).toInt() * _initial.inMilliseconds,
      _max.inMilliseconds,
    );

    // Добавляем небольшую случайность (jitter): множитель от 0,8 до 1,2
    final random = _random ?? Random();
    final randomMilliseconds =
        milliseconds * (1 + (random.nextDouble() * 2 - 1) * 0.2);

    return Duration(milliseconds: randomMilliseconds.round());
  }
}
