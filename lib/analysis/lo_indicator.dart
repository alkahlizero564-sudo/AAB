import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// Confirmed equal-high/equal-low liquidity pool. side: +1 buy-side, -1 sell-side.
class LiquidityPool {
  final int side;
  double price;
  double halfWidth;
  final int firstI;
  int lastI;
  int touches;
  bool swept = false;
  int sweptI = -1;

  LiquidityPool({
    required this.side,
    required this.price,
    required this.halfWidth,
    required this.firstI,
    required this.lastI,
    this.touches = 1,
  });

  double get top => price + halfWidth;
  double get bottom => price - halfWidth;
  bool get isStrong => touches >= 3;
}

/// Confirmed sweep-and-reclaim trade, with chart levels only (not execution fills).
class LiquidityTrade {
  final int i;
  final int dir; // +1 buy after SSL sweep; -1 sell after BSL sweep
  final double entry;
  final double stop;
  final double sweptPool;
  double get risk => (entry - stop).abs();
  double get tp1 => entry + dir * risk;
  double get tp2 => entry + dir * risk * 2;
  double get tp3 => entry + dir * risk * 3;
  int exitI = -1;
  String exitReason = '';

  LiquidityTrade({
    required this.i,
    required this.dir,
    required this.entry,
    required this.stop,
    required this.sweptPool,
  });
}

class LOResult {
  final List<LiquidityPool> pools;
  final List<LiquidityTrade> trades;
  final List<double> atrValues;
  final List<double?> movingLiquidity;

  const LOResult(this.pools, this.trades, this.atrValues,
      [this.movingLiquidity = const []]);
}

/// LO (Liquidity Observer): confirmed equal-high/low pools and wick-sweep reclaims.
/// Pivots use left/right confirmation; signals only use completed candles.
LOResult buildLo(List<Candle> candles, {int minTouchesForSignal = 3, bool useEma50Filter = true}) {
  const pivotLeft = 3;
  const pivotRight = 3;
  const linePivotRight = 1;
  const atrLen = 14;
  const poolAtrTolerance = 0.18;
  const stopAtrBuffer = 0.20;

  final n = candles.length;
  if (n == 0) return const LOResult([], [], [], []);
  final atrValues = atr(candles, atrLen);
  final ema50 = useEma50Filter ? ema([for (final candle in candles) candle.close], 50) : const <double>[];
  final pools = <LiquidityPool>[];
  final movingPools = <LiquidityPool>[];
  final trades = <LiquidityTrade>[];
  final movingLiquidity = List<double?>.filled(n, null);
  double? activeLiquidityPrice;
  var activeTrade = -1;
  final completedEnd = n - 2; // current app candle is live/unconfirmed.

  LiquidityPool addConfirmedPivot(
      int side, int pivotI, double price, double tolerance) {
    LiquidityPool? match;
    for (final pool in pools.reversed) {
      if (pool.swept || pool.side != side) continue;
      final allowed = math.max(pool.halfWidth, tolerance);
      if ((pool.price - price).abs() <= allowed) {
        match = pool;
        break;
      }
    }
    if (match == null) {
      pools.add(LiquidityPool(
        side: side,
        price: price,
        halfWidth: tolerance,
        firstI: pivotI,
        lastI: pivotI,
      ));
      return pools.last;
    } else {
      final oldTouches = match.touches;
      match.price = (match.price * oldTouches + price) / (oldTouches + 1);
      match.halfWidth = math.max(match.halfWidth, tolerance).toDouble();
      match.lastI = pivotI;
      match.touches++;
      return match;
    }
  }

  double addMovingPivot(int side, int pivotI, double price, double tolerance) {
    LiquidityPool? match;
    for (final pool in movingPools.reversed) {
      if (pool.side != side) continue;
      final allowed = math.max(pool.halfWidth, tolerance);
      if ((pool.price - price).abs() <= allowed) {
        match = pool;
        break;
      }
    }
    if (match == null) {
      movingPools.add(LiquidityPool(
        side: side,
        price: price,
        halfWidth: tolerance,
        firstI: pivotI,
        lastI: pivotI,
      ));
      return price;
    }
    final oldTouches = match.touches;
    match.price = (match.price * oldTouches + price) / (oldTouches + 1);
    match.halfWidth = math.max(match.halfWidth, tolerance).toDouble();
    match.lastI = pivotI;
    match.touches++;
    return match.price;
  }

  for (var i = 1; i <= completedEnd; i++) {
    final hadTradeAtStart = activeTrade >= 0;
    // Manage the existing setup first. If both stop and target trade inside one
    // candle, count the stop first because OHLC cannot reveal the path.
    if (activeTrade >= 0) {
      final trade = trades[activeTrade];
      if (trade.dir > 0) {
        if (candles[i].low <= trade.stop) {
          trade.exitI = i;
          trade.exitReason = 'وقف';
          activeTrade = -1;
        } else if (candles[i].high >= trade.tp3) {
          trade.exitI = i;
          trade.exitReason = 'TP3';
          activeTrade = -1;
        }
      } else {
        if (candles[i].high >= trade.stop) {
          trade.exitI = i;
          trade.exitReason = 'وقف';
          activeTrade = -1;
        } else if (candles[i].low <= trade.tp3) {
          trade.exitI = i;
          trade.exitReason = 'TP3';
          activeTrade = -1;
        }
      }
    }
    // Only pools confirmed before this bar can be swept on this bar.
    final sweptNow = <LiquidityPool>[];
    for (final pool in pools) {
      if (pool.swept || pool.touches < minTouchesForSignal) continue;
      final didSweep = pool.side > 0
          ? candles[i].high > pool.top && candles[i].close < pool.price
          : candles[i].low < pool.bottom && candles[i].close > pool.price;
      if (didSweep) {
        pool.swept = true;
        pool.sweptI = i;
        sweptNow.add(pool);
      }
    }

    if (!hadTradeAtStart && activeTrade < 0 && sweptNow.isNotEmpty && !atrValues[i].isNaN && atrValues[i] > 0 &&
        (!useEma50Filter || !ema50[i].isNaN)) {
      // Prefer the strongest pool first when one candle sweeps several zones;
      // use zone tightness and proximity as deterministic tie-breakers.
      sweptNow.sort((a, b) {
        final extreme = a.side > 0 ? candles[i].high : candles[i].low;
        final byTouches = b.touches.compareTo(a.touches);
        if (byTouches != 0) return byTouches;
        final byWidth = a.halfWidth.compareTo(b.halfWidth);
        if (byWidth != 0) return byWidth;
        return (a.price - extreme).abs().compareTo((b.price - extreme).abs());
      });
      final swept = sweptNow.first;
      final dir = -swept.side;
      // BUY only at/above EMA50; SELL only at/below it (signal candle is closed).
      if (!useEma50Filter || (dir > 0 ? candles[i].close >= ema50[i] : candles[i].close <= ema50[i])) {
        final entry = candles[i].close;
        final buffer = atrValues[i] * stopAtrBuffer;
        final stop = dir > 0 ? candles[i].low - buffer : candles[i].high + buffer;
        final risk = (entry - stop).abs();
        if (risk > 0) {
          final trade = LiquidityTrade(
            i: i,
            dir: dir,
            entry: entry,
            stop: stop,
            sweptPool: swept.price,
          );
          trades.add(trade);
          activeTrade = trades.length - 1;
        }
      }
    }

    // A local pivot becomes available only now, after pivotRight closed candles.
    final p = i - pivotRight;
    if (p >= pivotLeft && !atrValues[p].isNaN && atrValues[p] > 0) {
      var isHigh = true;
      var isLow = true;
      for (var j = p - pivotLeft; j <= p + pivotRight; j++) {
        if (j == p) continue;
        if (candles[j].high >= candles[p].high) isHigh = false;
        if (candles[j].low <= candles[p].low) isLow = false;
      }
      final tolerance = math.max(atrValues[p] * poolAtrTolerance, 1e-12).toDouble();
      if (isHigh) {
        addConfirmedPivot(1, p, candles[p].high, tolerance);
      }
      if (isLow) {
        addConfirmedPivot(-1, p, candles[p].low, tolerance);
      }
    }

    // The display line reacts after one closed candle; LO trade pools retain
    // their slower three-candle confirmation to avoid changing signal logic.
    final linePivot = i - linePivotRight;
    if (linePivot >= pivotLeft &&
        !atrValues[linePivot].isNaN &&
        atrValues[linePivot] > 0) {
      var isLineHigh = true;
      var isLineLow = true;
      for (var j = linePivot - pivotLeft; j <= i; j++) {
        if (j == linePivot) continue;
        if (candles[j].high >= candles[linePivot].high) isLineHigh = false;
        if (candles[j].low <= candles[linePivot].low) isLineLow = false;
      }
      final confirmedLevels = <double>[];
      final tolerance =
          math.max(atrValues[linePivot] * poolAtrTolerance, 1e-12).toDouble();
      if (isLineHigh) {
        confirmedLevels.add(
            addMovingPivot(1, linePivot, candles[linePivot].high, tolerance));
      }
      if (isLineLow) {
        confirmedLevels.add(
            addMovingPivot(-1, linePivot, candles[linePivot].low, tolerance));
      }
      if (confirmedLevels.isNotEmpty) {
        confirmedLevels.sort((a, b) =>
            (a - candles[i].close).abs().compareTo((b - candles[i].close).abs()));
        activeLiquidityPrice = confirmedLevels.first;
      }
    }
    movingLiquidity[i] = activeLiquidityPrice;
  }

  // Keep the last confirmed level visible through the live, unconfirmed candle.
  if (n > 1) movingLiquidity[n - 1] = activeLiquidityPrice;
  return LOResult(pools, trades, atrValues, movingLiquidity);
}
