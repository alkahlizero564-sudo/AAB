import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/almaestro.dart';
import 'package:aab/models.dart';

List<Candle> _trend({required bool up, int count = 120}) {
  final closes = [
    for (var i = 0; i < count; i++) 100.0 + (up ? 1 : -1) * i * 0.4,
  ];
  return [
    for (var i = 0; i < closes.length; i++)
      (() {
        final open = i == 0 ? closes[i] : closes[i - 1];
        final high = (open > closes[i] ? open : closes[i]) + 0.1;
        final low = (open < closes[i] ? open : closes[i]) - 0.1;
        return Candle(
          DateTime.utc(2025, 1, 1).add(Duration(minutes: i * 15)),
          open,
          high,
          low,
          closes[i],
          1000,
        );
      })(),
  ];
}

void _expectPlanGeometry(TradeSignal signal, Direction direction) {
  expect(signal.direction, direction);
  expect(signal.atr, greaterThan(0));
  expect(signal.entry, closeTo(signal.price, 1e-9));
  if (direction == Direction.buy) {
    expect(signal.stopLoss, lessThan(signal.entry));
    expect(signal.tp1, greaterThan(signal.entry));
    expect(signal.tp2, greaterThan(signal.tp1));
    expect(signal.tp3, greaterThan(signal.tp2));
  } else {
    expect(signal.stopLoss, greaterThan(signal.entry));
    expect(signal.tp1, lessThan(signal.entry));
    expect(signal.tp2, lessThan(signal.tp1));
    expect(signal.tp3, lessThan(signal.tp2));
  }
}

void main() {
  test('Al-Maestro requires enough candles for its EMA/ATR plan', () {
    expect(buildAlmaestro(_trend(up: true, count: 59)), isNull);
  });

  test('Al-Maestro creates a bullish plan with ordered risk levels', () {
    final signal = buildAlmaestro(_trend(up: true));
    expect(signal, isNotNull);
    _expectPlanGeometry(signal!, Direction.buy);
  });

  test('Al-Maestro creates a bearish plan with ordered risk levels', () {
    final signal = buildAlmaestro(_trend(up: false));
    expect(signal, isNotNull);
    _expectPlanGeometry(signal!, Direction.sell);
  });
}
