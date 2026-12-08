import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/indicators.dart';

void main() {
  group('Wilder RSI', () {
    test('returns neutral 50 when the price is completely flat', () {
      final values = rsi(List<double>.filled(24, 100), 14);

      expect(values.take(14).every((value) => value.isNaN), isTrue);
      expect(values[14], 50);
      expect(values.last, 50);
    });

    test('returns 100 for gains only and 0 for losses only', () {
      final rising = rsi(
        List<double>.generate(20, (i) => 100 + i.toDouble()),
        14,
      );
      final falling = rsi(
        List<double>.generate(20, (i) => 100 - i.toDouble()),
        14,
      );

      expect(rising[14], 100);
      expect(falling[14], 0);
    });

    test(
      'returns unavailable values for insufficient history or invalid period',
      () {
        expect(rsi([1, 2, 3], 3).every((value) => value.isNaN), isTrue);
        expect(rsi([1, 2, 3], 0).every((value) => value.isNaN), isTrue);
      },
    );
  });
}
