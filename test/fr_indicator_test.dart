import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/fr_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('FR single adaptive crossover line', () {
    test('initializes from the first 12 closes and excludes the live tail', () {
      final candles = [for (var i = 1; i <= 13; i++) _candle(i.toDouble())];
      final result = buildFr(candles);

      expect(result.average.take(11).every((value) => value.isNaN), isTrue);
      expect(result.average[11], closeTo(6.5, 1e-12));
      expect(result.average[12].isNaN, isTrue);

      final includingLast = buildFr(candles, includeLastCandle: true);
      expect(includingLast.average[12].isFinite, isTrue);
    });

    test(
      'uses 5-bar efficiency, 10-change median and fast adaptive recurrence',
      () {
        final closes = [for (var i = 100; i <= 112; i++) i.toDouble()];
        final candles = [for (final close in closes) _candle(close)];
        final result = buildFr(candles, includeLastCandle: true);
        final tanh =
            (math.exp(2 * (112 - 105.5) / 1.5) - 1) /
            (math.exp(2 * (112 - 105.5) / 1.5) + 1);
        final expected = 105.5 + 0.90 * 1.5 * tanh;

        expect(result.efficiencyRatio[12], closeTo(1, 1e-12));
        expect(result.medianAbsChange[12], closeTo(1, 1e-12));
        expect(result.average[12], closeTo(expected, 1e-10));
      },
    );

    test('does not let a changed unconfirmed final close affect the published line', () {
      final original = [for (var i = 100; i <= 116; i++) _candle(i.toDouble())];
      final changedTail = [...original]..[16] = _candle(99999);
      final first = buildFr(original);
      final second = buildFr(changedTail);

      expect(first.average[16].isNaN, isTrue);
      expect(second.average[16].isNaN, isTrue);
      expect(first.average[15], closeTo(second.average[15], 1e-12));
    });

    test(
      'persists FR independently and reads a legacy XPRO toggle',
      () {
        final layers = ChartLayers()
          ..epro = true
          ..fr = true;
        final restored = ChartLayers()..fromJson(layers.toJson());
        final copied = layers.copyWith();
        final legacy = ChartLayers()..fromJson({'epro': true, 'xpro': true});

        expect(restored.epro, isTrue);
        expect(restored.fr, isTrue);
        expect(copied.epro, isTrue);
        expect(copied.fr, isTrue);
        expect(legacy.epro, isTrue);
        expect(legacy.fr, isTrue);
        expect(layers.copyWith(fr: false).fr, isFalse);
        expect(layers.toJson().containsKey('fr'), isTrue);
        expect(layers.toJson().containsKey('xpro'), isFalse);
      },
    );

    test('buildFrRegime is causal, excludes live tail, and filters small chop', () {
      final bars = [
        for (var i = 0; i < 60; i++)
          _candle(100.0 + (i < 35 ? i * 0.4 : 14.0 + math.sin(i * 1.3) * 0.15)),
      ];
      final reg1 = buildFrRegime(bars);
      final changed = [...bars]..[59] = _candle(99999);
      final reg2 = buildFrRegime(changed);

      expect(reg1[59], equals(0));
      expect(reg2[59], equals(0));
      expect(reg1[58], equals(reg2[58]));
      expect(reg1[58], equals(1));
    });

    test('handles isolated non-finite closes without wiping the series', () {
      final candles = [for (var i = 1; i <= 25; i++) _candle(100.0 + i)];
      candles[0] = _candle(double.nan);
      candles[8] = _candle(double.nan);
      candles[18] = _candle(double.infinity);

      final result = buildFr(candles, includeLastCandle: true);
      for (var i = frInitPeriod - 1; i < candles.length; i++) {
        expect(result.average[i].isFinite, isTrue);
        expect(result.efficiencyRatio[i].isFinite, isTrue);
        expect(result.medianAbsChange[i].isFinite, isTrue);
      }

      final allNan = [for (var i = 0; i < 25; i++) _candle(double.nan)];
      final emptyResult = buildFr(allNan, includeLastCandle: true);
      expect(emptyResult.average.every((v) => v.isNaN), isTrue);
    });
  });
}

Candle _candle(double close) => Candle(
  DateTime.utc(2026, 1, 1),
  close - 0.1,
  close + 0.5,
  close - 0.5,
  close,
  100,
);
