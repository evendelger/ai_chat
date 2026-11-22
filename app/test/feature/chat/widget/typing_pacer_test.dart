import 'package:ai_chat/src/feature/chat/widget/typing_pacer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// [seconds] секунд кадрами по 16 мс
  void run(TypingPacer pacer, double seconds, int length) {
    const dt = 0.016;
    for (var t = 0.0; t < seconds; t += dt) {
      pacer.tick(dt, length);
    }
  }

  group('TypingPacer', () {
    test('небольшой текст печатается с базовой скоростью', () {
      final pacer = TypingPacer();
      run(pacer, 0.5, 100);

      expect(
        pacer.shown,
        closeTo(TypingPacer.minCharsPerSecond * 0.5, 2),
      );
    });

    test('быстрый поток ускоряет печать, но не выше предела', () {
      final pacer = TypingPacer();
      run(pacer, 3, 100000);
      final before = pacer.shown;
      run(pacer, 1, 100000);

      expect(
        pacer.shown - before,
        closeTo(TypingPacer.maxCharsPerSecond, 2),
      );
    });

    test('не обгоняет пришедший текст и сообщает, что догнал', () {
      final pacer = TypingPacer();
      run(pacer, 5, 10);

      expect(pacer.shown, 10);
      expect(pacer.caughtUp(10), isTrue);
      expect(pacer.tick(0.016, 10), isFalse);
      expect(pacer.tick(0.016, 11), isTrue);
    });

    test('укороченный текст обрезает показанное', () {
      final pacer = TypingPacer()..snapTo(50);

      expect(pacer.tick(0.016, 20), isFalse);
      expect(pacer.shown, 20);
    });
  });
}
