import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/lo_indicator.dart';
import 'package:aab/models.dart';

void main() {
  group('LO moving liquidity line', () {
    test('waits for one closed confirmation candle', () {
      final candles = _candles(18);
      candles[16] = _candle(16, high: 110);

      final result = buildLo(candles);

      // Index 17 is the live candle here, so its confirmation is not used.
      expect(result.movingLiquidity[16], isNull);
      expect(result.movingLiquidity[17], isNull);
    });

    test('moves to the newest confirmed level and stays fixed on live candle', () {
      final candles = _candles(23);
      candles[16] = _candle(16, high: 110);
      candles[20] = _candle(20, high: 112);
      // A live-candle wick must not cause another movement.
      candles[22] = _candle(22, high: 115);

      final result = buildLo(candles);

      expect(result.movingLiquidity[16], isNull);
      expect(result.movingLiquidity[17], 110);
      expect(result.movingLiquidity[20], 110);
      expect(result.movingLiquidity[21], 112);
      expect(result.movingLiquidity[22], 112);
      // The faster display line must not alter LO's signal/trade engine.
      expect(result.trades, isEmpty);
    });
  });
}

List<Candle> _candles(int length) => List.generate(
      length,
      (i) => _candle(i),
    );

Candle _candle(int i, {double high = 101, double low = 99}) => Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: i)),
      100,
      high,
      low,
      100,
      100,
    );
