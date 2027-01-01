import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/epro_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('EPRO adaptive close average', () {
    test('initializes from the first 30 closes and excludes the live tail', () {
      final candles = [for (var i = 1; i <= 31; i++) _candle(i, i.toDouble())];
      final result = buildEpro(candles);

      expect(result.average.take(29).every((value) => value.isNaN), isTrue);
      expect(result.average[29], closeTo(15.5, 1e-12));
      expect(result.average[30].isNaN, isTrue);

      final includingLast = buildEpro(candles, includeLastCandle: true);
      expect(includingLast.average[30].isFinite, isTrue);
    });

    test('uses ER, median absolute close change, and the specified recurrence', () {
      final closes = _risingSeed()..add(110);
      final candles = [
        for (var i = 0; i < closes.length; i++)
          // Vary OHLCV independently: EPRO must depend only on close.
          _candle(i, closes[i], open: 900.0 + i, high: 1200.0 + i, low: 1.0, volume: i.toDouble()),
      ];
      final result = buildEpro(candles, includeLastCandle: true);
      final tanhPointFour = (math.exp(0.8) - 1) / (math.exp(0.8) + 1);
      final expected = 109 + 1.25 * tanhPointFour;

      expect(result.average[29], closeTo(109, 1e-12));
      expect(result.efficiencyRatio[30], closeTo(1, 1e-12));
      expect(result.medianAbsChange[30], closeTo(1, 1e-12));
      expect(result.average[30], closeTo(expected, 1e-10));
    });

    test('does not let a changed, unconfirmed last candle affect published output', () {
      final original = _candles([..._risingSeed(), 109, 109, 109, 110, 111]);
      final changedTail = [...original];
      changedTail[34] = _candle(34, 99999);

      final first = buildEpro(original);
      final second = buildEpro(changedTail);

      expect(first.average[34].isNaN, isTrue);
      expect(second.average[34].isNaN, isTrue);
      expect(first.average[33], closeTo(second.average[33], 1e-12));
    });

    test('persists the EPRO toggle and remains backward compatible with old settings', () {
      final layers = ChartLayers()..epro = true;
      final restored = ChartLayers()..fromJson(layers.toJson());
      final copied = layers.copyWith();
      final oldSettings = ChartLayers()..fromJson({'d': true});

      expect(restored.epro, isTrue);
      expect(copied.epro, isTrue);
      expect(oldSettings.epro, isFalse);
      expect(oldSettings.d, isTrue);
    });

    test('handles isolated non-finite closes without wiping the series', () {
      final candles = [for (var i = 1; i <= 40; i++) _candle(i, 100.0 + i)];
      candles[0] = _candle(0, double.nan);
      candles[15] = _candle(15, double.nan);
      candles[32] = _candle(32, double.infinity);

      final result = buildEpro(candles, includeLastCandle: true);
      for (var i = eproInitPeriod - 1; i < candles.length; i++) {
        expect(result.average[i].isFinite, isTrue);
        expect(result.efficiencyRatio[i].isFinite, isTrue);
        expect(result.medianAbsChange[i].isFinite, isTrue);
      }

      final allNan = [for (var i = 0; i < 40; i++) _candle(i, double.nan)];
      final emptyResult = buildEpro(allNan, includeLastCandle: true);
      expect(emptyResult.average.every((v) => v.isNaN), isTrue);
    });
  });
}

List<double> _risingSeed() {
  final closes = [for (var i = 0; i < 20; i++) 111.25];
  closes.addAll([for (var i = 0; i < 10; i++) 100.0 + i]);
  return closes;
}

List<Candle> _candles(List<double> closes) => [
      for (var i = 0; i < closes.length; i++) _candle(i, closes[i]),
    ];

Candle _candle(
  int index,
  double close, {
  double? open,
  double? high,
  double? low,
  double volume = 100,
}) =>
    Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: index)),
      open ?? close - 0.1,
      high ?? close + 0.5,
      low ?? close - 0.5,
      close,
      volume,
    );
