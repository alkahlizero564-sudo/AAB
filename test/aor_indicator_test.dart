import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/aor_indicator.dart';
import 'package:aab/models.dart';

void main() {
  group('AOR order-block rejection signals', () {
    test('emits a buy after bullish BOS and first bullish retest', () {
      final candles = _bullishSetup();
      final signals = aorSignals(
          candles, bosLookback: 10, requireTrendAlignment: false);

      expect(signals, hasLength(1));
      final signal = signals.single;
      expect(signal.isBuy, isTrue);
      expect(signal.index, 25);
      expect(signal.zoneIndex, 22);
      expect(signal.entry, greaterThan(signal.stopLoss));
      expect(signal.takeProfit, greaterThan(signal.entry));
      expect(signal.zoneTop, greaterThan(signal.zoneBottom));
    });

    test('emits a sell after bearish BOS and first bearish retest', () {
      final candles = _bearishSetup();
      final signals = aorSignals(
          candles, bosLookback: 10, requireTrendAlignment: false);

      expect(signals, hasLength(1));
      final signal = signals.single;
      expect(signal.isBuy, isFalse);
      expect(signal.index, 25);
      expect(signal.zoneIndex, 22);
      expect(signal.stopLoss, greaterThan(signal.entry));
      expect(signal.takeProfit, lessThan(signal.entry));
    });

    test('requires a same-direction FVG after the displacement', () {
      final candles = _bullishSetup();
      // Keep the bullish BOS, but remove the three-candle bullish gap.
      candles[24] = _candle(24, 104.0, 104.4, 100.8, 104.2);

      expect(
          aorSignals(candles,
              bosLookback: 10, requireTrendAlignment: false),
          isEmpty);
    });

    test('requires a preceding opposite-side liquidity sweep', () {
      final candles = _bullishSetup();
      // Remove the sell-side sweep while keeping the BOS, FVG, and OB retest.
      candles[21] = _candle(21, 100.2, 101, 99, 100.1);

      expect(
          aorSignals(candles,
              bosLookback: 10, requireTrendAlignment: false),
          isEmpty);
    });

    test('strict mode rejects setups without trend history', () {
      final candles = _bullishSetup();

      expect(aorSignals(candles, bosLookback: 10), isEmpty);
    });

    test('does not signal on an unconfirmed final candle by default', () {
      final candles = _bullishSetup()..removeLast();
      // The retest candle is now the last, potentially live candle.
      expect(
          aorSignals(candles,
              bosLookback: 10, requireTrendAlignment: false),
          isEmpty);
      expect(
        aorSignals(candles,
            bosLookback: 10,
            includeLastCandle: true,
            requireTrendAlignment: false),
        hasLength(1),
      );
    });

    test('consumes the zone if the first touch has no directional rejection',
        () {
      final candles = _bullishSetup();
      candles[25] =
          _candle(25, 100.5, 102, 100, 100.2); // touched, but bearish close
      candles[26] = _candle(26, 100.3, 102, 99.8, 101.5); // later bullish touch

      expect(
        aorSignals(candles,
            bosLookback: 10,
            includeLastCandle: true,
            requireTrendAlignment: false),
        isEmpty,
      );
    });
  });
}

List<Candle> _bullishSetup() {
  final candles = <Candle>[];
  for (var i = 0; i < 22; i++) {
    candles.add(_candle(i, 100.2, 101, 99, 100.1));
  }
  candles[21] = _candle(21, 100.2, 101, 98.5, 100.1); // sell-side sweep
  candles.add(_candle(22, 100.8, 101, 99, 100.0)); // last bearish candle: OB
  candles.add(_candle(23, 100.5, 104.5, 100.4, 104.0)); // displacement + BOS
  candles.add(_candle(24, 104.0, 104.4, 103.9, 104.2)); // confirms the impulse
  candles.add(_candle(25, 100.6, 102, 100.2, 101.5)); // bullish rejection at OB
  candles.add(_candle(26, 101.5, 102, 101.0, 101.4)); // live/unconfirmed tail
  return candles;
}

List<Candle> _bearishSetup() {
  final candles = <Candle>[];
  for (var i = 0; i < 22; i++) {
    candles.add(_candle(i, 99.8, 101, 99, 99.9));
  }
  candles[21] = _candle(21, 99.8, 101.5, 99, 99.9); // buy-side sweep
  candles.add(_candle(22, 99.2, 101, 99, 100.0)); // last bullish candle: OB
  candles.add(_candle(23, 99.5, 99.6, 95.5, 96.0)); // displacement + BOS
  candles.add(_candle(24, 96.0, 96.1, 95.6, 95.8)); // confirms the impulse
  candles.add(_candle(25, 99.4, 100, 98, 98.5)); // bearish rejection at OB
  candles.add(_candle(26, 98.5, 99, 98.0, 98.4)); // live/unconfirmed tail
  return candles;
}

Candle _candle(int index, double open, double high, double low, double close) =>
    Candle(DateTime.utc(2026, 1, 1).add(Duration(minutes: index)), open, high,
        low, close, 100);
