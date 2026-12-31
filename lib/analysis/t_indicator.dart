import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

class TSignal {
  final int index;
  final int direction; // +1 = BUY (SSL sweep), -1 = SELL (BSL sweep)
  final double entry;
  final double stopLoss;
  final double tp1; // 1.0R (تأمين الدخول بعد تحقيقه)
  final double tp2; // 2.0R
  final double sweptPoolPrice;
  final int poolStartIndex;

  const TSignal({
    required this.index,
    required this.direction,
    required this.entry,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.sweptPoolPrice,
    required this.poolStartIndex,
  });

  bool get isBuy => direction > 0;
  double get risk => (entry - stopLoss).abs();
}

class TResult {
  final List<TSignal> signals;
  const TResult({required this.signals});
}

class _LiquidityPool {
  double price;
  int touches;
  int firstIndex;
  int lastIndex;

  _LiquidityPool(this.price, this.touches, this.firstIndex, this.lastIndex);
}

/// مؤشر T (Liquidity Sweep & Reclaim):
/// يرصد مجمّعات السيولة السببية (BSL / SSL) الناضجة، ويلتقط سحب السيولة والارتداد
/// المتوافق مع الاتجاه وكفاءة الحركة، مع مستويات وقف بنيوية وهدفين (TP1 1.0R / TP2 2.0R).
TResult buildT(
  List<Candle> candles, {
  bool includeLastCandle = false,
}) {
  final n = candles.length;
  if (n < 60) return const TResult(signals: []);

  const pivotLeft = 4;
  const pivotRight = 2;
  const minPoolAge = 10;
  const maxPoolAge = 100;
  const minSlopeAtr = 0.06;
  const minSweepAtr = 0.05;
  const maxSweepAtr = 2.0;
  const minClv = 0.12;
  const minEr = 0.12;
  const slBufferAtr = 0.90;
  const minRiskAtr = 1.4;
  const maxRiskAtr = 3.2;
  const cooldownBars = 6;
  const erPeriod = 14;
  const eps = 1e-12;

  final atrV = atr(candles, 14);
  final closes = [for (final c in candles) c.close];
  final emaFast = ema(closes, 20);
  final emaSlow = ema(closes, 50);

  final bsl = <_LiquidityPool>[];
  final ssl = <_LiquidityPool>[];
  final signals = <TSignal>[];
  var lastSignal = -cooldownBars - 1;

  void addPool(List<_LiquidityPool> list, double price, double tol, int idx) {
    for (var k = list.length - 1; k >= 0; k--) {
      if ((list[k].price - price).abs() <= tol) {
        final t = list[k].touches;
        list[k].price = (list[k].price * t + price) / (t + 1);
        list[k].touches = t + 1;
        list[k].lastIndex = idx;
        return;
      }
    }
    list.add(_LiquidityPool(price, 1, idx, idx));
    if (list.length > 22) list.removeAt(0);
  }

  final lastBar = includeLastCandle ? n - 1 : n - 2;
  for (var i = pivotLeft + pivotRight + 1; i <= lastBar; i++) {
    final p = i - pivotRight;
    if (p >= pivotLeft && !atrV[p].isNaN && atrV[p] > 0) {
      var isHigh = true;
      var isLow = true;
      for (var k = p - pivotLeft; k <= p + pivotRight; k++) {
        if (k == p) continue;
        if (candles[k].high >= candles[p].high) isHigh = false;
        if (candles[k].low <= candles[p].low) isLow = false;
      }
      final tol = atrV[p] * 0.25;
      if (isHigh) addPool(bsl, candles[p].high, tol, p);
      if (isLow) addPool(ssl, candles[p].low, tol, p);
    }

    bsl.removeWhere((e) => i - e.lastIndex > maxPoolAge);
    ssl.removeWhere((e) => i - e.lastIndex > maxPoolAge);

    if (i < 56 || i - lastSignal < cooldownBars) continue;
    final a = atrV[i];
    final ef = emaFast[i];
    final es = emaSlow[i];
    final esLag = emaSlow[i - 5];
    if (a.isNaN || a <= eps || ef.isNaN || es.isNaN || esLag.isNaN) continue;

    final netMove = (candles[i].close - candles[i - erPeriod].close).abs();
    var pathSum = 0.0;
    for (var k = i - erPeriod + 1; k <= i; k++) {
      pathSum += (candles[k].close - candles[k - 1].close).abs();
    }
    final er = pathSum > 0 ? (netMove / pathSum).clamp(0.0, 1.0) : 0.0;
    if (er < minEr) continue;

    final candle = candles[i];
    final range = candle.high - candle.low;
    if (range <= eps) continue;
    final clv = ((candle.close - candle.low) - (candle.high - candle.close)) / range;

    final trNow = math.max(
      range,
      math.max(
        (candle.high - candles[i - 1].close).abs(),
        (candle.low - candles[i - 1].close).abs(),
      ),
    );
    if (trNow > 2.0 * a) continue;
    if ((candle.close - ef).abs() > 2.0 * a) continue;

    final slope = (es - esLag) / a;
    final bullTrend = candle.close > es && ef > es && slope >= minSlopeAtr;
    final bearTrend = candle.close < es && ef < es && -slope >= minSlopeAtr;

    _LiquidityPool? sweptSsl;
    for (var k = ssl.length - 1; k >= 0; k--) {
      final pool = ssl[k];
      if (i - pool.lastIndex < minPoolAge) continue;
      final depth = pool.price - candle.low;
      if (depth >= minSweepAtr * a &&
          depth <= maxSweepAtr * a &&
          candle.close > pool.price) {
        sweptSsl = pool;
        ssl.removeAt(k);
        break;
      }
    }
    if (sweptSsl != null && bullTrend && clv >= minClv) {
      final entry = candle.close;
      final rawSl = candle.low - slBufferAtr * a;
      final risk = ((entry - rawSl).clamp(minRiskAtr * a, maxRiskAtr * a))
          .toDouble();
      signals.add(
        TSignal(
          index: i,
          direction: 1,
          entry: entry,
          stopLoss: entry - risk,
          tp1: entry + risk,
          tp2: entry + risk * 2.0,
          sweptPoolPrice: sweptSsl.price,
          poolStartIndex: sweptSsl.firstIndex,
        ),
      );
      lastSignal = i;
      continue;
    }

    _LiquidityPool? sweptBsl;
    for (var k = bsl.length - 1; k >= 0; k--) {
      final pool = bsl[k];
      if (i - pool.lastIndex < minPoolAge) continue;
      final depth = candle.high - pool.price;
      if (depth >= minSweepAtr * a &&
          depth <= maxSweepAtr * a &&
          candle.close < pool.price) {
        sweptBsl = pool;
        bsl.removeAt(k);
        break;
      }
    }
    if (sweptBsl != null && bearTrend && clv <= -minClv) {
      final entry = candle.close;
      final rawSl = candle.high + slBufferAtr * a;
      final risk = ((rawSl - entry).clamp(minRiskAtr * a, maxRiskAtr * a))
          .toDouble();
      signals.add(
        TSignal(
          index: i,
          direction: -1,
          entry: entry,
          stopLoss: entry + risk,
          tp1: entry - risk,
          tp2: entry - risk * 2.0,
          sweptPoolPrice: sweptBsl.price,
          poolStartIndex: sweptBsl.firstIndex,
        ),
      );
      lastSignal = i;
    }
  }

  return TResult(signals: signals);
}
