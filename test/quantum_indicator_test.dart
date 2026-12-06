import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/epro_indicator.dart';
import 'package:aab/analysis/quantum_indicator.dart';
import 'package:aab/models.dart';

void main() {
  group('VO EPRO trend', () {
    test('publishes the EPRO curve as its only trend line', () {
      final candles = [
        for (var i = 0; i < 90; i++) _candle(i, 100 + i.toDouble()),
      ];

      final result = buildQuantum(candles);
      final expected = buildEpro(candles).average;

      expect(result.eproAverage, hasLength(candles.length));
      for (var i = 0; i < candles.length; i++) {
        if (expected[i].isNaN) {
          expect(result.eproAverage[i].isNaN, isTrue);
        } else {
          expect(result.eproAverage[i], closeTo(expected[i], 1e-12));
        }
      }
    });

    test('uses EPRO position and slope for the directional bias', () {
      final candles = [
        for (var i = 0; i < 90; i++) _candle(i, 100 + i.toDouble()),
      ];

      final result = buildQuantum(candles);

      expect(result.bias[40], 1);
      expect(result.bias[80], 1);
    });
  });
}

Candle _candle(int index, double close) => Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: index)),
      close - 0.1,
      close + 0.5,
      close - 0.5,
      close,
      100,
    );
