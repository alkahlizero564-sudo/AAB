import 'package:flutter_test/flutter_test.dart';

import 'package:aab/analysis/tr_indicator.dart';
import 'package:aab/models.dart';

List<Candle> _candles(int n) {
  final out = <Candle>[];
  var close = 100.0;
  for (var i = 0; i < n; i++) {
    // موجة حتمية فيها قمم/قيعان، من دون أي بيانات مستقبلية داخل الشمعة.
    final wave = (i % 12 < 6 ? 1.0 : -1.0) * (i % 6) * 0.7;
    final open = close;
    close += (i % 12 < 6 ? 1.4 : -1.2) + wave * 0.05;
    final high = (open > close ? open : close) + 0.9;
    final low = (open < close ? open : close) - 0.9;
    out.add(Candle(DateTime.utc(2024, 1, 1).add(Duration(hours: i)), open, high, low, close));
  }
  return out;
}

void main() {
  test('TR returns no signal before its minimum history', () {
    final result = buildTR(_candles(19));
    expect(result.trades, isEmpty);
    expect(result.setups, isEmpty);
  });

  test('TR never emits a trade on the live/unconfirmed last candle', () {
    final candles = _candles(180);
    final result = buildTR(candles);
    for (final setup in result.setups) {
      expect(setup.bosI, lessThan(candles.length - 1));
    }
    for (final trade in result.trades) {
      expect(trade.i, lessThan(candles.length - 1));
      expect(trade.bosI, lessThan(trade.i));
      expect(trade.tp1, trade.dir > 0 ? greaterThan(trade.entry) : lessThan(trade.entry));
      expect(trade.tp3, trade.dir > 0 ? greaterThan(trade.tp2) : lessThan(trade.tp2));
      expect(trade.initialStop, trade.dir > 0 ? lessThan(trade.entry) : greaterThan(trade.entry));
    }
  });

  test('TR is deterministic and does not mutate the candle input', () {
    final candles = _candles(220);
    final closes = candles.map((c) => c.close).toList();
    final first = buildTR(candles);
    final second = buildTR(candles);
    expect(first.trades.length, second.trades.length);
    expect(first.setups.length, second.setups.length);
    expect(candles.map((c) => c.close), closes);
  });
}
