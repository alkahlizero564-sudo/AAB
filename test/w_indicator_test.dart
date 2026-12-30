import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/w_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('W indicator', () {
    test('returns NaN lines and zero signals when fewer than 45 candles are given', () {
      final shortBars = _candles(const Duration(hours: 4), count: 44);
      final w = buildW(shortBars);

      expect(w.fastLine.length, equals(44));
      expect(w.slowLine.length, equals(44));
      expect(w.signals.length, equals(44));
      expect(w.fastLine.every((v) => v.isNaN), isTrue);
      expect(w.slowLine.every((v) => v.isNaN), isTrue);
      expect(w.signals.every((v) => v == 0), isTrue);
    });

    test('computes causally across timeframes and prefixes', () {
      final minuteBars = _candles(const Duration(minutes: 5));
      final dailyBars = _candles(const Duration(days: 1));
      final intraday = buildW(minuteBars);
      final daily = buildW(dailyBars);
      final prefix = buildW(minuteBars.sublist(0, 140));

      expect(intraday.fastLine.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.slowLine.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.signals.where((v) => v != 0), isNotEmpty);

      for (var i = 0; i < minuteBars.length; i++) {
        if (intraday.fastLine[i].isFinite) {
          expect(daily.fastLine[i], closeTo(intraday.fastLine[i], 1e-10));
          expect(daily.slowLine[i], closeTo(intraday.slowLine[i], 1e-10));
        }
        expect(daily.signals[i], equals(intraday.signals[i]));
        if (i < 140) {
          if (prefix.fastLine[i].isFinite) {
            expect(prefix.fastLine[i], closeTo(intraday.fastLine[i], 1e-10));
            expect(prefix.slowLine[i], closeTo(intraday.slowLine[i], 1e-10));
          }
          expect(prefix.signals[i], equals(intraday.signals[i]));
        }
      }
    });

    test('strictly alternates BUY and SELL crossover signals with 10-bar min gap', () {
      final bars = _candles(const Duration(hours: 4), count: 320);
      final w = buildW(bars);

      var lastSign = 0;
      var lastI = -999;
      for (var i = 0; i < w.signals.length; i++) {
        final s = w.signals[i];
        if (s == 0) continue;
        expect(s == 1 || s == -1, isTrue);
        expect(s, isNot(equals(lastSign)));
        expect(i - lastI, greaterThanOrEqualTo(10));
        lastSign = s;
        lastI = i;
      }
    });

    test('ChartLayers preserves w across json and copyWith', () {
      expect(ChartLayers().w, isFalse);
      final layers = ChartLayers()..w = true;
      final copy = layers.copyWith();
      expect(copy.w, isTrue);
      expect(layers.copyWith(w: false).w, isFalse);

      final restored = ChartLayers()..fromJson(layers.toJson());
      expect(restored.w, isTrue);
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
