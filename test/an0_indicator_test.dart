import 'package:flutter_test/flutter_test.dart';

import 'package:aab/analysis/an0_indicator.dart';
import 'package:aab/models.dart';

List<Candle> _candles(int n) {
  final out = <Candle>[];
  var close = 100.0;
  for (var i = 0; i < n; i++) {
    final wave = (i % 12 < 6 ? 1.0 : -1.0) * (i % 6) * 0.7;
    final open = close;
    close += (i % 12 < 6 ? 1.4 : -1.2) + wave * 0.05;
    final high = (open > close ? open : close) + 0.9;
    final low = (open < close ? open : close) - 0.9;
    out.add(Candle(DateTime.utc(2024, 1, 1).add(Duration(hours: i)), open, high, low, close));
  }
  return out;
}

List<(int, int, double, double, double)> _signature(AN0Result result) => [
      for (final signal in result.signals)
        (signal.index, signal.direction, signal.entry, signal.invalidation, signal.target),
    ];

void main() {
  test('AN0 returns no results without its minimum history', () {
    expect(buildAN0(_candles(20)).signals, isEmpty);
  });

  test('AN0 never confirms on the live last candle', () {
    final candles = _candles(220);
    final result = buildAN0(candles);
    for (final signal in result.signals) {
      expect(signal.index, lessThan(candles.length - 1));
      expect(signal.sweepIndex, lessThan(signal.bosIndex));
      expect(signal.bosIndex, lessThan(signal.index));
      expect(signal.fvgTop, greaterThan(signal.fvgBottom));
      expect(signal.direction, anyOf(1, -1));
      expect(
        signal.invalidation,
        signal.direction > 0 ? lessThan(signal.entry) : greaterThan(signal.entry),
      );
      expect(
        signal.target,
        signal.direction > 0 ? greaterThan(signal.entry) : lessThan(signal.entry),
      );
    }
  });

  test('changing the live candle cannot repaint a closed AN0 signal', () {
    final candles = _candles(220);
    final before = _signature(buildAN0(candles));
    final last = candles.last;
    final changed = List<Candle>.of(candles)
      ..[candles.length - 1] = Candle(
        last.time,
        last.open,
        last.open + 50,
        last.open - 50,
        last.open + 25,
      );
    expect(_signature(buildAN0(changed)), before);
  });

  test('AN0 is deterministic and does not mutate candle input', () {
    final candles = _candles(240);
    final closes = candles.map((c) => c.close).toList();
    final first = buildAN0(candles);
    final second = buildAN0(candles);
    expect(_signature(first), _signature(second));
    expect(candles.map((c) => c.close), closes);
    if (first.signals.isEmpty) {
      expect(first.latest, isNull);
    } else {
      expect(first.latest, same(first.signals.last));
    }
  });

  test('AN0 does not repeat signals in the same direction', () {
    final signals = buildAN0(_candles(320)).signals;
    for (var i = 1; i < signals.length; i++) {
      expect(signals[i].direction, isNot(signals[i - 1].direction));
      expect(signals[i].index - signals[i - 1].index, greaterThan(12));
    }
  });
}
