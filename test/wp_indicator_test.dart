import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/indicators.dart';
import 'package:aab/analysis/wp_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('WP indicator', () {
    test('returns empty/NaN outputs when fewer than 40 candles are given', () {
      final shortBars = _candles(const Duration(hours: 4), count: 39);
      final wp = buildWp(shortBars);

      expect(wp.line.length, equals(39));
      expect(wp.above.length, equals(39));
      expect(wp.strength.length, equals(39));
      expect(wp.line.every((v) => v.isNaN), isTrue);
      expect(wp.above.every((v) => !v), isTrue);
      expect(wp.strength.every((v) => v == 0.0), isTrue);
    });

    test('computes causally across timeframes and prefixes', () {
      final minuteBars = _candles(const Duration(minutes: 5));
      final dailyBars = _candles(const Duration(days: 1));
      final intraday = buildWp(minuteBars);
      final daily = buildWp(dailyBars);
      final prefix = buildWp(minuteBars.sublist(0, 120));

      expect(intraday.line.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.line.last.isFinite, isTrue);
      for (var i = 0; i < minuteBars.length; i++) {
        if (intraday.line[i].isFinite) {
          expect(daily.line[i], closeTo(intraday.line[i], 1e-10));
          expect(daily.above[i], equals(intraday.above[i]));
          expect(daily.strength[i], closeTo(intraday.strength[i], 1e-10));
          expect(intraday.strength[i], inInclusiveRange(0.0, 1.0));
        } else {
          expect(daily.line[i].isNaN, isTrue);
        }
        if (i < 120) {
          if (prefix.line[i].isFinite) {
            expect(prefix.line[i], closeTo(intraday.line[i], 1e-10));
            expect(prefix.above[i], equals(intraday.above[i]));
            expect(prefix.strength[i], closeTo(intraday.strength[i], 1e-10));
          } else {
            expect(prefix.line[i].isNaN, isTrue);
          }
        }
      }
    });

    test('applies ATR hysteresis deadband when updating above flag', () {
      final bars = _candles(const Duration(hours: 4), count: 240);
      final wp = buildWp(bars);
      final atrV = atr(bars, 14);
      const hystAtr = 0.20;

      var firstFinite = -1;
      for (var i = 0; i < bars.length; i++) {
        if (!wp.line[i].isFinite) continue;
        if (firstFinite == -1) {
          firstFinite = i;
          expect(wp.above[i], equals(bars[i].close >= wp.line[i]));
          continue;
        }
        final band = hystAtr * atrV[i];
        final prev = wp.above[i - 1];
        final close = bars[i].close;
        if (prev && close < wp.line[i] - band) {
          expect(wp.above[i], isFalse);
        } else if (!prev && close > wp.line[i] + band) {
          expect(wp.above[i], isTrue);
        } else if ((close - wp.line[i]).abs() <= band) {
          expect(wp.above[i], equals(prev));
        }
      }
      expect(firstFinite, equals(35));
    });

    test('keeps WP disabled by default and persists its switch', () {
      expect(ChartLayers().wp, isFalse);
      final selected = ChartLayers()..wp = true;
      final restored = ChartLayers()..fromJson(selected.toJson());
      final copied = selected.copyWith();

      expect(restored.wp, isTrue);
      expect(copied.wp, isTrue);
      expect(selected.copyWith(wp: false).wp, isFalse);
      expect(selected.toJson().containsKey('wp'), isTrue);
    });
  });
}

List<Candle> _candles(Duration step, {int count = 180}) {
  final start = DateTime.utc(2025, 1, 1);
  return [
    for (var i = 0; i < count; i++)
      _candle(
        start.add(step * i),
        1.10 +
            0.00012 * i +
            0.0009 * math.sin(i * 0.14) +
            0.0003 * math.sin(i * 0.55),
      ),
  ];
}

Candle _candle(DateTime time, double close) => Candle(
  time,
  close - 0.00004,
  close + 0.00035,
  close - 0.00032,
  close,
  0,
);
