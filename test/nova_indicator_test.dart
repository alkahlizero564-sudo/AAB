import 'package:flutter_test/flutter_test.dart';

import 'package:aab/analysis/nova_indicator.dart';
import 'package:aab/models.dart';

void main() {
  test('NOVA waits for enough history before scanning', () {
    final candles = List.generate(
      100,
      (i) => Candle(
        DateTime.utc(2025, 1, 1).add(Duration(hours: i)),
        100,
        101,
        99,
        100.2,
      ),
    );
    expect(novaSignals(candles), isEmpty);
  });

  test('NOVA excludes the live candle by default', () {
    final candles = List.generate(
      220,
      (i) => Candle(
        DateTime.utc(2025, 1, 1).add(Duration(hours: i)),
        100,
        101,
        99,
        100,
      ),
    );
    final signals = novaSignals(candles);
    expect(signals.every((signal) => signal.index < candles.length - 1), isTrue);
  });

  test('NOVA FLOW is empty before its rolling window and valid afterward', () {
    final candles = List.generate(
      60,
      (i) => Candle(
        DateTime.utc(2025, 1, 1).add(Duration(hours: i)),
        100 + i * 0.08,
        101 + i * 0.08,
        99 + i * 0.08,
        100.4 + i * 0.08,
      ),
    );
    final channel = novaChannel(candles);

    expect(channel.take(41).every((point) => point.center.isNaN), isTrue);
    expect(channel[42].center.isFinite, isTrue);
    expect(channel[42].upper > channel[42].center, isTrue);
    expect(channel[42].lower < channel[42].center, isTrue);
  });

  test('NOVA signal exposes ordered three targets', () {
    const signal = NovaSignal(
      index: 10,
      direction: 1,
      sweepIndex: 8,
      entry: 100,
      stopLoss: 99,
      tp1: 101,
      tp2: 101.5,
      tp3: 102,
      confidence: 100,
      sweepLevel: 99.5,
      rangeTop: 101,
      rangeBottom: 99,
    );
    expect(signal.tp1, lessThan(signal.tp2));
    expect(signal.tp2, lessThan(signal.tp3));
    expect(signal.takeProfit, signal.tp2);
  });
}
