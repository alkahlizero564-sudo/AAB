import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/fl_indicator.dart';
import 'package:aab/models.dart';

List<Candle> _waves() {
  final closes = [
    for (var i = 0; i < 20; i++) 108 - i * 0.4,
    for (var i = 0; i < 20; i++) 100.8 + i * 0.6,
    for (var i = 0; i < 16; i++) 112 - i * 0.7,
    for (var i = 0; i < 18; i++) 101.8 + i * 0.7,
  ];
  return [
    for (var i = 0; i < closes.length; i++)
      Candle(
        DateTime.utc(2025, 1, 1).add(Duration(minutes: i * 15)),
        i == 0 ? closes[i] : closes[i - 1],
        closes[i] + 0.25,
        closes[i] - 0.25,
        closes[i],
        1000,
      ),
  ];
}

void main() {
  test('FL emits only confirmed crossovers matching the two-line state', () {
    final result = buildFl(_waves());
    expect(result.state, contains(1));
    expect(result.state, contains(-1));
    expect(result.signals, isNotEmpty);
    for (final signal in result.signals) {
      expect(signal.index, greaterThan(0));
      expect(result.state[signal.index], signal.direction);
    }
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
