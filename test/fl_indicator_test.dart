import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/fl_indicator.dart';
import 'package:aab/models.dart';

List<Candle> _waves() {
  final closes = <double>[
    100, 100.4, 100.8, 101.2, 101.6, 102.0, 102.4, 102.8, 103.2,
    103.6, 103.0, 102.4, 101.8, 101.2, 100.6, 100.0, 99.4, 98.8,
    98.2, 97.6, 98.2, 98.8, 99.4, 100.0, 100.6, 101.2,
  ];
  return [
    for (var i = 0; i < closes.length; i++)
      Candle(
        DateTime.utc(2025, 1, 1).add(Duration(minutes: i * 15)),
        closes[i] - 0.15,
        closes[i] + 0.25,
        closes[i] - 0.25,
        closes[i],
        1000,
      ),
  ];
}

void main() {
  test('FL emits both BUY and SELL on confirmed line crossovers', () {
    final result = buildFl(_waves());
    expect(result.signals, isNotEmpty);
    expect(result.signals.any((s) => s.isBuy), isTrue);
    expect(result.signals.any((s) => !s.isBuy), isTrue);
  });

  test('green is above red for BUY state and below for SELL state', () {
    final result = buildFl(_waves());
    for (var i = 0; i < result.state.length; i++) {
      if (result.state[i] > 0) {
        expect(result.green[i], greaterThan(result.red[i]));
      } else if (result.state[i] < 0) {
        expect(result.green[i], lessThan(result.red[i]));
      }
    }
  });

  test('FL keeps leading warmup values invalid until EMA and ATR are ready', () {
    final result = buildFl(_waves());
    expect(result.green.take(13).any((v) => v.isNaN), isTrue);
    expect(result.red.take(13).any((v) => v.isNaN), isTrue);
  });
}
