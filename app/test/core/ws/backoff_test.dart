import 'dart:math';

import 'package:ai_chat/src/core/ws/backoff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Backoff', () {
    // Базовые задержки без jitter, мс: 1, 2, 4, 8, 16 с, дальше потолок 30 с
    const expectedBase = [1000, 2000, 4000, 8000, 16000, 30000, 30000, 30000];

    Backoff backoff(double randomValue) => Backoff(
      initial: const Duration(seconds: 1),
      max: const Duration(seconds: 30),
      random: _FixedRandom(randomValue),
    );

    test('при nextDouble() == 0.5 jitter нулевой', () {
      final b = backoff(0.5);

      for (var i = 0; i < expectedBase.length; i++) {
        expect(b.next(retryCount: i).inMilliseconds, expectedBase[i]);
      }
    });

    test('при 0.0 получается нижняя граница (×0,8)', () {
      final b = backoff(0);

      for (var i = 0; i < expectedBase.length; i++) {
        expect(
          b.next(retryCount: i).inMilliseconds,
          (expectedBase[i] * 0.8).round(),
        );
      }
    });

    test('при 0.9999 — верхняя (≈×1,2)', () {
      final b = backoff(0.9999);

      for (var i = 0; i < expectedBase.length; i++) {
        expect(
          b.next(retryCount: i).inMilliseconds,
          closeTo(expectedBase[i] * 1.2, expectedBase[i] * 0.001),
        );
      }
    });

    test('большой retryCount не переполняется и упирается в потолок', () {
      final b = backoff(0.5);

      for (final retryCount in [10, 63, 64, 100, 1 << 30]) {
        expect(
          b.next(retryCount: retryCount),
          const Duration(seconds: 30),
          reason: 'retryCount: $retryCount',
        );
      }
    });
  });
}

/// `Random` с фиксированным `nextDouble()` — для детерминированного jitter
class _FixedRandom implements Random {
  _FixedRandom(this._value);

  final double _value;

  @override
  double nextDouble() => _value;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  int nextInt(int max) => throw UnimplementedError();
}
