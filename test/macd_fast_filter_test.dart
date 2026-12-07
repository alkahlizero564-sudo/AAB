import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/indicators.dart';
import 'package:aab/models.dart';

List<Candle> _trendWithPullbacks() {
  final candles = <Candle>[];
  var previous = 100.0;
  for (var i = 0; i < 600; i++) {
    final base = (i <= 300 ? 100.0 + i * 0.02 : 106.0 - (i - 300) * 0.02)
        .toDouble();
    final close =
        (base +
                math.sin(2 * math.pi * i / 12) +
                0.35 * math.sin(2 * math.pi * i / (12 * 0.47)))
            .toDouble();
    final open = previous;
    candles.add(
      Candle(
        DateTime.utc(2025, 1, 1).add(Duration(minutes: 5 * i)),
        open,
        math.max(open, close).toDouble() + 0.18,
        math.min(open, close).toDouble() - 0.18,
        close,
        1000,
      ),
    );
    previous = close;
  }
  return candles;
}

void main() {
  test('fast MACD emits sparse event signals after trend/momentum filters', () {
    final candles = _trendWithPullbacks();
    final result = macdFastFiltered(candles);
    final events = <int>[];
    for (var i = 0; i < result.signals.length; i++) {
      if (result.signals[i] != 0) events.add(i);
    }

    expect(events, isNotEmpty);
    expect(result.signals, contains(1));
    expect(result.signals, contains(-1));
    for (var i = 1; i < events.length; i++) {
      expect(events[i] - events[i - 1], greaterThan(5));
    }
  });

  test(
    'every fast MACD event satisfies direction, candle, EMA and ATR rules',
    () {
      final candles = _trendWithPullbacks();
      final closes = candles.map((c) => c.close).toList();
      final values = macd(closes, 8, 21, 5);
      final trend = ema(closes, 50);
      final volatility = atr(candles, 14);
      final result = macdFastFiltered(candles);

      for (var i = 1; i < result.signals.length; i++) {
        final direction = result.signals[i];
        if (direction == 0) continue;
        final threshold = volatility[i] * 0.05;
        if (direction > 0) {
          expect(values.line[i - 1], lessThanOrEqualTo(values.signal[i - 1]));
          expect(values.line[i], greaterThan(values.signal[i]));
          expect(values.line[i], greaterThan(0));
          expect(values.hist[i], greaterThanOrEqualTo(threshold));
          expect(values.hist[i], greaterThan(values.hist[i - 1]));
          expect(candles[i].close, greaterThan(trend[i]));
          expect(candles[i].close, greaterThan(candles[i].open));
        } else {
          expect(
            values.line[i - 1],
            greaterThanOrEqualTo(values.signal[i - 1]),
          );
          expect(values.line[i], lessThan(values.signal[i]));
          expect(values.line[i], lessThan(0));
          expect(values.hist[i], lessThanOrEqualTo(-threshold));
          expect(values.hist[i], lessThan(values.hist[i - 1]));
          expect(candles[i].close, lessThan(trend[i]));
          expect(candles[i].close, lessThan(candles[i].open));
        }
      }
    },
  );
}
