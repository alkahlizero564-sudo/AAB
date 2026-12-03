import '../models.dart';
import '../services/settings_service.dart';
import 'indicators.dart';
import 'smc.dart';

/// وضع اختبار: إشارة واحدة فقط = سحب السيولة (Liquidity Sweep)، بدون أي شرط آخر.
class SweepOnly {
  static TradeSignal decide(List<Candle> c, AppSettings s) {
    final n = c.length;
    final price = n > 0 ? c.last.close : 0.0;
    final now = n > 0 ? c.last.time : DateTime.now();

    TradeSignal none(String why, [double a = 0]) => TradeSignal(
          direction: Direction.neutral,
          score: 0,
          price: price,
          entry: price,
          stopLoss: 0,
          tp1: 0,
          tp2: 0,
          tp3: 0,
          atr: a,
          votes: const [],
          patterns: const [],
          reasons: [why],
          htfTrend: 0,
          time: now,
        );

    if (n < 60) return none('بيانات غير كافية');
    final at = atr(c, 14);
    final a = at[n - 1].isNaN ? (c.last.high - c.last.low) : at[n - 1];
    if (a <= 0) return none('ATR صفر', a);

    final sw = liquiditySweeps(c, equalLevels(c, a));
    if (sw.isEmpty) return none('لا سحب سيولة في آخر 3 شموع', a);

    final SweepEvent e = sw.last;
    final buy = e.bias > 0;
    final sg = buy ? 1 : -1;

    var sl = buy ? e.extreme - 0.1 * a : e.extreme + 0.1 * a;
    var risk = (price - sl).abs();
    if (risk < 0.5 * a) {
      risk = 0.5 * a;
      sl = price - sg * risk;
    }
    if (risk > 3 * a) return none('الوقف بعيد جداً (أكثر من 3 ATR)', a);

    return TradeSignal(
      direction: buy ? Direction.buy : Direction.sell,
      score: sg * 60.0,
      price: price,
      entry: price,
      stopLoss: sl,
      tp1: price + sg * risk * s.rr1,
      tp2: price + sg * risk * s.rr2,
      tp3: price + sg * risk * s.rr3,
      atr: a,
      votes: [IndicatorVote('Liquidity Sweep', e.name, e.bias)],
      patterns: const [],
      reasons: [e.name],
      htfTrend: 0,
      time: now,
      grade: 'B',
    );
  }
}
