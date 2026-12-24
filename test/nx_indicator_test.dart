import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/nx_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('NX Moving Wave indicator', () {
    test('returns empty/NaN outputs when fewer than 50 candles are given', () {
      final shortBars = _candles(const Duration(hours: 4), count: 49);
      final nx = buildNx(shortBars);

      expect(nx.signals.length, equals(49));
      expect(nx.line.length, equals(49));
      expect(nx.trend.length, equals(49));
      expect(nx.energy.length, equals(49));
      expect(nx.signals.every((v) => v == 0), isTrue);
      expect(nx.line.every((v) => v.isNaN), isTrue);
      expect(nx.trend.every((v) => v == 0), isTrue);
      expect(nx.energy.every((v) => v == 0.0), isTrue);
    });

    test('computes causally across timeframes and prefixes', () {
      final minuteBars = _candles(const Duration(minutes: 15), count: 300);
      final dailyBars = _candles(const Duration(days: 1), count: 300);
      final intraday = buildNx(minuteBars);
      final daily = buildNx(dailyBars);
      final prefix = buildNx(minuteBars.sublist(0, 170));

      expect(intraday.signals.where((v) => v != 0), isNotEmpty);
      expect(intraday.line.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.line.last.isFinite, isTrue);

      for (var i = 0; i < minuteBars.length; i++) {
        expect(daily.signals[i], equals(intraday.signals[i]));
        expect(daily.trend[i], equals(intraday.trend[i]));
        if (intraday.line[i].isFinite) {
          expect(daily.line[i], closeTo(intraday.line[i], 1e-10));
          expect(daily.energy[i], closeTo(intraday.energy[i], 1e-10));
          expect(intraday.energy[i], inInclusiveRange(0.30, 1.0));
        } else {
          expect(daily.line[i].isNaN, isTrue);
        }

        if (i < 170) {
          expect(prefix.signals[i], equals(intraday.signals[i]));
          expect(prefix.trend[i], equals(intraday.trend[i]));
          if (prefix.line[i].isFinite) {
            expect(prefix.line[i], closeTo(intraday.line[i], 1e-10));
          } else {
            expect(prefix.line[i].isNaN, isTrue);
          }
        }
      }
    });

    test('strictly alternates BUY and SELL with minimum gap of 8 bars and syncs trend color', () {
      final bars = _candles(const Duration(hours: 4), count: 380);
      final nx = buildNx(bars);

      var lastSign = 0;
      var lastIndex = -999;
      for (var i = 0; i < nx.signals.length; i++) {
        final s = nx.signals[i];
        if (s != 0) {
          expect(s == 1 || s == -1, isTrue);
          expect(s, isNot(equals(lastSign)));
          expect(i - lastIndex, greaterThanOrEqualTo(8));
          expect(nx.trend[i], equals(s));
          lastSign = s;
          lastIndex = i;
        } else if (lastSign != 0) {
          expect(nx.trend[i], equals(lastSign));
        }
      }
      expect(lastSign, isNot(equals(0)));
    });

    test('ChartLayers keeps nx disabled by default and persists its switch', () {
      expect(ChartLayers().nx, isFalse);
      final layers = ChartLayers()..nx = true;
      final copy = layers.copyWith();
      expect(copy.nx, isTrue);
      expect(layers.copyWith(nx: false).nx, isFalse);

      final restored = ChartLayers()..fromJson(layers.toJson());
      expect(restored.nx, isTrue);
      expect(layers.toJson().containsKey('nx'), isTrue);
    });

    test('flips trend and emits BUY promptly on downtrend-to-uptrend reversal', () {
      final start = DateTime.utc(2026, 1, 1);
      var price = 120.0;
      final bars = List<Candle>.generate(180, (i) {
        final close = i < 100
            ? 120.0 - 0.35 * i
            : 85.0 + 0.45 * (i - 100);
        final open = price;
        final high = math.max(open, close) + 0.4;
        final low = math.min(open, close) - 0.4;
        price = close;
        return Candle(
          start.add(const Duration(minutes: 15) * i),
          open,
          high,
          low,
          close,
          1000.0,
        );
      });
      final nx = buildNx(bars);
      expect(nx.trend[99], equals(-1));
      final firstBullish = nx.trend.indexWhere((t) => t == 1, 100);
      expect(firstBullish, greaterThanOrEqualTo(100));
      expect(firstBullish, lessThanOrEqualTo(118));
      expect(nx.trend.last, equals(1));
      expect(nx.signals.sublist(100).any((s) => s == 1), isTrue);
    });
  });
}

List<Candle> _candles(Duration step, {int count = 300}) {
  final start = DateTime.utc(2026, 1, 1);
  var price = 100.0;
  return List<Candle>.generate(count, (i) {
    final wave = math.sin(i / 14.0) * 14.0 + math.cos(i / 31.0) * 6.0;
    final open = price;
    final close = math.max(15.0, 100.0 + wave + (i * 0.04));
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
