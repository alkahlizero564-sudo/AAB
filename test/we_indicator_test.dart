import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/indicators.dart';
import 'package:aab/analysis/we_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('WE timeframe support & upgraded signal engine', () {
    test('computes through the latest bar independent of candle duration', () {
      final minuteBars = _candles(const Duration(minutes: 5));
      final dailyBars = _candles(const Duration(days: 1));
      final intraday = buildWe(minuteBars);
      final daily = buildWe(dailyBars);

      expect(intraday.score.where((value) => value.isFinite), isNotEmpty);
      expect(intraday.line.where((value) => value.isFinite), isNotEmpty);
      expect(intraday.score.last.isFinite, isTrue);
      expect(intraday.line.last.isFinite, isTrue);
      for (var i = 0; i < minuteBars.length; i++) {
        if (intraday.score[i].isFinite) {
          expect(daily.score[i], closeTo(intraday.score[i], 1e-10));
          expect(daily.line[i], closeTo(intraday.line[i], 1e-10));
        } else {
          expect(daily.score[i].isNaN, isTrue);
        }
      }
    });

    test('updates the WE endpoint when the live candle price changes', () {
      final original = _candles(const Duration(minutes: 5));
      final changed = [...original];
      final last = changed.last;
      changed[changed.length - 1] = _candle(last.time, last.close + 0.005);

      final before = buildWe(original);
      final after = buildWe(changed);
      final volatility = atr(original, 14);
      expect(before.line.last.isFinite, isTrue);
      expect(after.line.last.isFinite, isTrue);
      expect(
        (before.line.last - original.last.close).abs(),
        lessThan(3.0 * volatility.last),
      );
      expect(after.line.last, isNot(closeTo(before.line.last, 1e-12)));
    });

    test('keeps WE disabled by default and persists its switch', () {
      expect(ChartLayers().we, isFalse);
      final selected = ChartLayers()..we = true;
      final restored = ChartLayers()..fromJson(selected.toJson());
      final copied = selected.copyWith();

      expect(restored.we, isTrue);
      expect(copied.we, isTrue);
      expect(selected.copyWith(we: false).we, isFalse);
      expect(selected.toJson().containsKey('we'), isTrue);
    });

    test('produces continuous finite values without NaN gaps after warmup', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = [
        for (var i = 0; i < 160; i++)
          _candle(
            start.add(const Duration(minutes: 5) * i),
            i < 80 ? 1.1000 : 1.1000 + 0.0001 * (i - 80),
          ),
      ];
      final res = buildWe(bars);
      final firstFinite = res.line.indexWhere((v) => v.isFinite);
      expect(firstFinite, greaterThanOrEqualTo(0));
      for (var i = firstFinite; i < bars.length; i++) {
        expect(res.score[i].isFinite, isTrue);
        expect(res.line[i].isFinite, isTrue);
      }
      expect(res.bullish.length, bars.length);
    });

    test('tracks directional reversal cleanly in bullish state', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = [
        for (var i = 0; i < 200; i++)
          _candle(
            start.add(const Duration(minutes: 5) * i),
            i < 100
                ? 1.10 + 0.0004 * i
                : 1.14 - 0.0005 * (i - 100),
          ),
      ];
      final res = buildWe(bars);
      expect(res.bullish[99], isTrue);
      expect(res.bullish.last, isFalse);
    });

    test('emits strictly alternating buy/sell signals synced 100% with bullish color', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = <Candle>[];
      for (var i = 0; i < 260; i++) {
        final close = 1.12 + 0.025 * math.sin(i / 14.0);
        final prevClose = i == 0 ? close : 1.12 + 0.025 * math.sin((i - 1) / 14.0);
        final open = prevClose;
        bars.add(Candle(
          start.add(const Duration(hours: 4) * i),
          open,
          math.max(open, close) + 0.0012,
          math.min(open, close) - 0.0012,
          close,
          1000,
        ));
      }
      final res = buildWe(bars);
      expect(res.signals.length, bars.length);
      expect(res.signals.any((s) => s == 1), isTrue);
      expect(res.signals.any((s) => s == -1), isTrue);

      var lastSign = 0;
      var lastIndex = -999;
      for (var i = 1; i < res.signals.length; i++) {
        final s = res.signals[i];
        final colorFlipped = res.bullish[i] != res.bullish[i - 1];
        if (s != 0) {
          expect(s, isNot(equals(lastSign)));
          expect(i - lastIndex, greaterThanOrEqualTo(6));
          expect(colorFlipped, isTrue);
          expect(res.bullish[i], equals(s == 1));
          lastSign = s;
          lastIndex = i;
        } else {
          expect(colorFlipped, isFalse);
        }
      }
    });

    test('turns bullish promptly on downtrend-to-uptrend reversal without staying red', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = [
        for (var i = 0; i < 180; i++)
          _candle(
            start.add(const Duration(minutes: 15) * i),
            i < 100
                ? 1.15 - 0.0005 * i
                : 1.10 + 0.00045 * (i - 100),
          ),
      ];
      final res = buildWe(bars);
      expect(res.bullish[99], isFalse);
      final firstBullishAfterBottom = res.bullish.indexWhere((b) => b, 100);
      expect(firstBullishAfterBottom, greaterThanOrEqualTo(100));
      expect(firstBullishAfterBottom, lessThanOrEqualTo(112));
      expect(res.bullish.last, isTrue);
    });

    test('turns bullish on strong breakout even when extended above EPRO', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = [
        for (var i = 0; i < 160; i++)
          _candle(
            start.add(const Duration(hours: 1) * i),
            i < 110
                ? 1.20 - 0.0004 * i
                : 1.156 + 0.0025 * (i - 110),
          ),
      ];
      final res = buildWe(bars);
      expect(res.bullish[109], isFalse);
      expect(res.bullish.last, isTrue);
      expect(res.signals.sublist(110).any((s) => s == 1), isTrue);
    });

    test('resists false color flicker in tight sideways chop', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = [
        for (var i = 0; i < 140; i++)
          _candle(
            start.add(const Duration(minutes: 15) * i),
            1.1200 + (i.isEven ? 0.00018 : -0.00018),
          ),
      ];
      final res = buildWe(bars);
      final signalCount = res.signals.where((s) => s != 0).length;
      expect(signalCount, lessThanOrEqualTo(2));
    });

    test('maintains ratcheting trail channel below bullish wave and above bearish wave', () {
      final start = DateTime.utc(2025, 1, 1);
      final bars = [
        for (var i = 0; i < 180; i++)
          _candle(
            start.add(const Duration(minutes: 15) * i),
            i < 90
                ? 1.10 + 0.0005 * i
                : 1.145 - 0.0006 * (i - 90),
          ),
      ];
      final res = buildWe(bars);
      for (var i = 25; i < bars.length; i++) {
        expect(res.trail[i].isFinite, isTrue);
        if (res.bullish[i]) {
          expect(res.trail[i], lessThanOrEqualTo(res.line[i]));
          if (res.bullish[i - 1] && res.signals[i] == 0) {
            expect(res.trail[i], greaterThanOrEqualTo(res.trail[i - 1] - 1e-12));
          }
        } else {
          expect(res.trail[i], greaterThanOrEqualTo(res.line[i]));
          if (!res.bullish[i - 1] && res.signals[i] == 0) {
            expect(res.trail[i], lessThanOrEqualTo(res.trail[i - 1] + 1e-12));
          }
        }
      }
    });
  });
}

List<Candle> _candles(Duration step) {
  final start = DateTime.utc(2025, 1, 1);
  return [
    for (var i = 0; i < 180; i++)
      _candle(
        start.add(step * i),
        1.10 + 0.00008 * i +
            0.0007 * math.sin(i * 0.17) +
            0.00025 * math.sin(i * 0.63),
      ),
  ];
}

Candle _candle(DateTime time, double close) => Candle(
  time,
  close - 0.00003,
  close + 0.00030,
  close - 0.00028,
  close,
  0,
);
