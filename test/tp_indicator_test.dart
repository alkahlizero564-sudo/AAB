import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/tp_indicator.dart';
import 'package:aab/models.dart';

List<Candle> _bullishSetup({
  int count = 22,
  Duration step = const Duration(days: 1),
}) {
  final bars = List.generate(count, (i) {
    final time = DateTime.utc(2023, 1, 1).add(step * i);
    return Candle(time, 100, 103, 98, 101);
  });
  bars[5] = Candle(bars[5].time, 105, 110, 104, 106);
  bars[8] = Candle(bars[8].time, 96, 98, 90, 95);
  bars[11] = Candle(bars[11].time, 109, 115, 108, 110);
  bars[14] = Candle(bars[14].time, 100, 103, 95, 101);
  bars[18] = Candle(bars[18].time, 113, 115, 103, 110);
  bars[19] = Candle(bars[19].time, 111, 122, 110, 120);
  bars[20] = Candle(bars[20].time, 110, 116, 109, 114);
  if (count > 21) {
    bars[21] = Candle(bars[21].time, 114, 118, 112, 116);
  }
  return bars;
}

List<Candle> _bearishSetup({
  int count = 22,
  Duration step = const Duration(days: 1),
}) {
  final bars = List.generate(count, (i) {
    final time = DateTime.utc(2023, 1, 1).add(step * i);
    return Candle(time, 100, 103, 98, 101);
  });
  bars[5] = Candle(bars[5].time, 105, 110, 102, 104);
  bars[8] = Candle(bars[8].time, 94, 98, 90, 95);
  bars[11] = Candle(bars[11].time, 101, 105, 99, 100);
  bars[14] = Candle(bars[14].time, 90, 93, 85, 89);
  bars[18] = Candle(bars[18].time, 90, 95, 85, 93);
  bars[19] = Candle(bars[19].time, 90, 91, 79, 80);
  bars[20] = Candle(bars[20].time, 92, 93, 86, 88);
  bars[21] = Candle(bars[21].time, 87, 90, 85, 86);
  return bars;
}

DateTime _fullyClosed(List<Candle> bars) =>
    bars.last.time.add(const Duration(days: 2));

void main() {
  test('creates a buy after bullish BOS and demand-body retest at 4R', () {
    final bars = _bullishSetup();
    final result = buildTp(bars, nowUtc: _fullyClosed(bars));
    expect(result.trades, isNotEmpty);
    final trade = result.latest!;
    expect(trade.isBuy, isTrue);
    expect(trade.entryI, trade.signalI + 1);
    expect(
      trade.target4R,
      closeTo(trade.entry + 4 * (trade.entry - trade.stop), 1e-9),
    );
    expect(trade.swingHighI, 11);
    expect(trade.swingLowI, 14);
  });

  test('creates a sell after bearish BOS and supply-body retest at 4R', () {
    final bars = _bearishSetup();
    final result = buildTp(bars, nowUtc: _fullyClosed(bars));
    expect(result.trades, isNotEmpty);
    final trade = result.latest!;
    expect(trade.isBuy, isFalse);
    expect(trade.entryI, trade.signalI + 1);
    expect(
      trade.target4R,
      closeTo(trade.entry - 4 * (trade.stop - trade.entry), 1e-9),
    );
    expect(trade.swingHighI, 11);
    expect(trade.swingLowI, 14);
  });

  test('does not emit a retest signal from an incomplete daily candle', () {
    final bars = _bullishSetup(count: 21);
    final duringLastCandle = bars.last.time.add(const Duration(hours: 12));
    final result = buildTp(bars, nowUtc: duringLastCandle);
    expect(result.trades, isEmpty);
  });

  for (final timeframe in ['30m', '1h', '4h']) {
    test('supports $timeframe buy and sell setups at 4R', () {
      final duration = tpDurationForTimeframe(timeframe)!;
      final bullish = _bullishSetup(step: duration);
      final bearish = _bearishSetup(step: duration);
      final now =
          bullish.last.time.add(duration).add(const Duration(seconds: 1));

      final buyResult = buildTp(
        bullish,
        nowUtc: now,
        candleDuration: duration,
      );
      final sellResult = buildTp(
        bearish,
        nowUtc: now,
        candleDuration: duration,
      );

      expect(buyResult.latest?.isBuy, isTrue);
      expect(sellResult.latest?.isBuy, isFalse);
      expect(
        buyResult.latest!.target4R,
        closeTo(
          buyResult.latest!.entry +
              4 * (buyResult.latest!.entry - buyResult.latest!.stop),
          1e-9,
        ),
      );
      expect(
        sellResult.latest!.target4R,
        closeTo(
          sellResult.latest!.entry -
              4 * (sellResult.latest!.stop - sellResult.latest!.entry),
          1e-9,
        ),
      );
    });
  }

  test('excludes the unfinished 30m candle using its own duration', () {
    final duration = tpDurationForTimeframe('30m')!;
    final bars = _bullishSetup(count: 21, step: duration);
    final duringLastCandle = bars.last.time.add(const Duration(minutes: 15));
    final result = buildTp(
      bars,
      nowUtc: duringLastCandle,
      candleDuration: duration,
    );
    expect(result.trades, isEmpty);
  });

  test('limits TP timeframe support to documented chart intervals', () {
    expect(tpDurationForTimeframe('30m'), const Duration(minutes: 30));
    expect(tpDurationForTimeframe('1h'), const Duration(hours: 1));
    expect(tpDurationForTimeframe('4h'), const Duration(hours: 4));
    expect(tpDurationForTimeframe('1d'), const Duration(days: 1));
    expect(tpDurationForTimeframe('15m'), isNull);
  });
}
