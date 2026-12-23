import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/wp_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('WP indicator', () {
    test('computes causally across timeframes', () {
      final minuteBars = _candles(const Duration(minutes: 5));
      final dailyBars = _candles(const Duration(days: 1));
      final intraday = buildWp(minuteBars);
      final daily = buildWp(dailyBars);

      expect(intraday.line.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.line.last.isFinite, isTrue);
      for (var i = 0; i < minuteBars.length; i++) {
        if (intraday.line[i].isFinite) {
          expect(daily.line[i], closeTo(intraday.line[i], 1e-10));
          expect(daily.above[i], equals(intraday.above[i]));
        } else {
          expect(daily.line[i].isNaN, isTrue);
        }
      }
    });

    test('sets above flag according to close vs line', () {
      final bars = _candles(const Duration(hours: 4));
      final wp = buildWp(bars);
      for (var i = 0; i < bars.length; i++) {
        if (wp.line[i].isFinite) {
          expect(wp.above[i], equals(bars[i].close >= wp.line[i]));
        }
      }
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

List<Candle> _candles(Duration step) {
  final start = DateTime.utc(2025, 1, 1);
  return [
    for (var i = 0; i < 180; i++)
      _candle(
        start.add(step * i),
        1.10 + 0.00012 * i +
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
