import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/ss_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('SS indicator', () {
    test('returns all zero signals when fewer than 60 candles are given', () {
      final shortBars = _candles(const Duration(hours: 4), count: 59);
      final ss = buildSs(shortBars);

      expect(ss.signals.length, equals(59));
      expect(ss.signals.every((v) => v == 0), isTrue);
    });

    test('computes causally across timeframes and prefixes', () {
      final minuteBars = _candles(const Duration(minutes: 5));
      final dailyBars = _candles(const Duration(days: 1));
      final intraday = buildSs(minuteBars);
      final daily = buildSs(dailyBars);
      final prefix = buildSs(minuteBars.sublist(0, 140));

      expect(intraday.signals.where((v) => v != 0), isNotEmpty);
      for (var i = 0; i < minuteBars.length; i++) {
        expect(daily.signals[i], equals(intraday.signals[i]));
        if (i < 140) {
          expect(prefix.signals[i], equals(intraday.signals[i]));
        }
      }
    });

    test('strictly alternates BUY and SELL with minimum gap of 8 bars', () {
      final bars = _candles(const Duration(hours: 4), count: 320);
      final ss = buildSs(bars);

      var lastSign = 0;
      var lastIndex = -999;
      for (var i = 0; i < ss.signals.length; i++) {
        final s = ss.signals[i];
        if (s == 0) continue;
        expect(s == 1 || s == -1, isTrue);
        expect(s, isNot(equals(lastSign)));
        expect(i - lastIndex, greaterThanOrEqualTo(8));
        lastSign = s;
        lastIndex = i;
      }
    });

    test('ChartLayers preserves ss across json and copyWith', () {
      final layers = ChartLayers()..ss = true;
      final copy = layers.copyWith();
      expect(copy.ss, isTrue);

      final restored = ChartLayers()..fromJson(layers.toJson());
      expect(restored.ss, isTrue);
    });

    test('produces signals on zero-volume candles', () {
      final zeroVolBars = [
        for (final c in _candles(const Duration(hours: 4), count: 260))
          Candle(c.time, c.open, c.high, c.low, c.close, 0.0),
      ];
      final ss = buildSs(zeroVolBars);
      expect(ss.signals.where((v) => v != 0), isNotEmpty);
    });
  });
}

List<Candle> _candles(Duration step, {int count = 260}) {
  final start = DateTime.utc(2026, 1, 1);
  var price = 100.0;
  return List<Candle>.generate(count, (i) {
    final wave = math.sin(i / 10.0) * 3.8 + math.cos(i / 23.0) * 2.2;
    final open = price;
    final close = math.max(10.0, 100.0 + wave + (i * 0.04));
    final high = math.max(open, close) + 1.1;
    final low = math.min(open, close) - 1.1;
    price = close;
    return Candle(
      start.add(step * i),
      open,
      high,
      low,
      close,
      1000.0 + (i % 7) * 180.0,
    );
  });
}
