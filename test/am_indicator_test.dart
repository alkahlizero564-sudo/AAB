import 'package:flutter_test/flutter_test.dart';

import 'package:aab/analysis/am_indicator.dart';
import 'package:aab/models.dart';

List<Candle> _candles({required bool buy}) {
  final out = <Candle>[];
  for (var i = 0; i < 220; i++) {
    const base = 100.0;
    out.add(Candle(DateTime.utc(2024, 1, 1).add(Duration(hours: i)), base, base + 1, base - 1, base + 0.2));
  }
  // Reference candle: above EMA for buy, below EMA for sell.
  if (buy) {
    out.add(Candle(DateTime.utc(2024, 1, 10), 100, 102, 99, 101));
    out.add(Candle(DateTime.utc(2024, 1, 10, 1), 100.5, 101.5, 98.7, 101.2));
    out.add(Candle(DateTime.utc(2024, 1, 10, 2), 101.2, 103, 100.8, 102.5));
  } else {
    out.add(Candle(DateTime.utc(2024, 1, 10), 100, 101, 98, 99));
    out.add(Candle(DateTime.utc(2024, 1, 10, 1), 99.5, 102.8, 98.8, 99.5));
    out.add(Candle(DateTime.utc(2024, 1, 10, 2), 99.5, 99.8, 97.5, 98.2));
  }
  out.add(Candle(DateTime.utc(2024, 1, 10, 3), 100, 101, 99, 100.2));
  return out;
}

void main() {
  test('AM detects a swept-low bullish CRT reclaim', () {
    final signals = amSignals(_candles(buy: true));
    expect(signals.any((s) => s.isBuy), isTrue);
  });

  test('AM detects a swept-high bearish CRT reclaim', () {
    final signals = amSignals(_candles(buy: false));
    expect(signals.any((s) => !s.isBuy), isTrue);
  });

  test('AM does not signal on the final candle by default', () {
    final candles = _candles(buy: true);
    final signals = amSignals(candles);
    expect(signals.every((s) => s.index < candles.length - 1), isTrue);
  });
}
