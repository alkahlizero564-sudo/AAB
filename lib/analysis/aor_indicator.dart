import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// AOR: AAB Order-Block Rejection with fixed SMC confluence.
/// The SMC rules are intentionally hard-coded: internal/swing structure,
/// CHoCH, equal-liquidity sweeps, higher-timeframe levels, premium/discount,
/// and quality filters for the displacement, FVG, and order block.
class AorSignal {
  final int index;
  final int direction; // +1 = buy, -1 = sell
  final int zoneIndex;
  final int overallTrend; // +1 = bullish, -1 = bearish, 0 = neutral/unknown
  final int marketStructure; // swing structure: +1 bullish, -1 bearish
  final int internalStructure;
  final int choch; // +1 bullish CHoCH, -1 bearish CHoCH, 0 none
  final int higherTimeframeBias;
  final int premiumDiscount; // +1 premium, -1 discount
  final bool equalLiquidity;
  final double entry;
  final double stopLoss;
  final double takeProfit;
  final double zoneTop;
  final double zoneBottom;

  const AorSignal({
    required this.index,
    required this.direction,
    required this.zoneIndex,
    required this.overallTrend,
    required this.marketStructure,
    required this.internalStructure,
    required this.choch,
    required this.higherTimeframeBias,
    required this.premiumDiscount,
    required this.equalLiquidity,
    required this.entry,
    required this.stopLoss,
    required this.takeProfit,
    required this.zoneTop,
    required this.zoneBottom,
  });

  bool get isBuy => direction > 0;
}

class _AorZone {
  final int bornIndex;
  final int direction;
  final int sourceIndex;
  final double top;
  final double bottom;
  bool dead = false;

  _AorZone({
    required this.bornIndex,
    required this.direction,
    required this.sourceIndex,
    required this.top,
    required this.bottom,
  });
}

class _Structure {
  final int internal;
  final int swing;
  final int choch;
  const _Structure(this.internal, this.swing, this.choch);
}

/// Calculates the AOR signal series.
///
/// In normal application use the SMC confluence below is always active. The
/// existing [requireTrendAlignment] argument is retained only for backwards
/// compatibility with the original unit fixtures; production calls use its
/// default true value.
List<AorSignal> aorSignals(
  List<Candle> candles, {
  int bosLookback = 20,
  int obSearchBars = 6,
  int maxZoneAge = 100,
  double minImpulseAtr = 1.2,
  double minFvgAtr = 0.15,
  int sweepLookback = 12,
  int liquidityPoolLookback = 5,
  double minSweepDepthAtr = 0.10,
  double rewardRisk = 2.0,
  double stopAtrBuffer = 0.15,
  bool requireTrendAlignment = true,
  bool includeLastCandle = false,
}) {
  final n = candles.length;
  final out = <AorSignal>[];
  if (bosLookback < 2 ||
      obSearchBars < 1 ||
      sweepLookback < 1 ||
      liquidityPoolLookback < 2 ||
      minFvgAtr < 0 ||
      minSweepDepthAtr < 0 ||
      rewardRisk <= 0) return out;
  // The app always calls the fixed-SMC mode with enough history. The shorter
  // threshold keeps the original synthetic unit fixtures usable when they
  // explicitly request the legacy test-only escape hatch.
  final minimumCandles = requireTrendAlignment
      ? math.max(220, bosLookback + 4)
      : math.max(18, bosLookback + 4);
  if (n < minimumCandles) return out;

  // Fixed SMC settings. They are deliberately not exposed as UI controls.
  const internalLeft = 1;
  const internalRight = 1;
  const swingLeft = 2;
  const swingRight = 2;
  const equalToleranceAtr = 0.15;
  const premiumLookback = 50;
  const maxObAtr = 2.0;
  const maxFvgAtr = 3.0;

  final end = includeLastCandle ? n : n - 1;
  final atrValues = atr(candles, 14);
  final ema200 = ema([for (final candle in candles) candle.close], 200);
  final zones = <_AorZone>[];
  final seenSources = <int>{};
  final firstIndex = math.max(16, bosLookback + 2);

  double candleAtr(int i) {
    final value = atrValues[i];
    if (!value.isNaN && value.isFinite && value > 0) return value;
    return math.max(candles[i].high - candles[i].low, 0.0);
  }

  List<double> pivots(int i, int left, int right, bool highs) {
    final result = <double>[];
    final lastPivot = i - right;
    if (lastPivot < left) return result;
    for (var p = left; p <= lastPivot; p++) {
      var valid = true;
      for (var j = p - left; j <= p + right; j++) {
        if (j == p) continue;
        if (highs && candles[j].high >= candles[p].high) valid = false;
        if (!highs && candles[j].low <= candles[p].low) valid = false;
      }
      if (valid) result.add(highs ? candles[p].high : candles[p].low);
    }
    return result;
  }

  int biasFromPivots(List<double> highs, List<double> lows) {
    if (highs.length < 2 || lows.length < 2) return 0;
    final hh = highs.last > highs[highs.length - 2];
    final hl = lows.last > lows[lows.length - 2];
    final lh = highs.last < highs[highs.length - 2];
    final ll = lows.last < lows[lows.length - 2];
    if (hh && hl) return 1;
    if (lh && ll) return -1;
    return 0;
  }

  _Structure structureAt(int i) {
    final internal = biasFromPivots(
      pivots(i, internalLeft, internalRight, true),
      pivots(i, internalLeft, internalRight, false),
    );
    final swing = biasFromPivots(
      pivots(i, swingLeft, swingRight, true),
      pivots(i, swingLeft, swingRight, false),
    );
    // A CHoCH is a confirmed internal turn against the previous swing bias.
    final choch = internal != 0 && swing != 0 && internal != swing ? internal : 0;
    return _Structure(internal, swing, choch);
  }

  int overallTrendAt(int i) {
    if (i < 0 || i >= ema200.length || ema200[i].isNaN) return 0;
    if (candles[i].close > ema200[i]) return 1;
    if (candles[i].close < ema200[i]) return -1;
    return 0;
  }

  /// Returns the completed previous UTC-day range before i. This avoids using
  /// a future candle and works for 1H, 4H, and other intraday feeds without a
  /// user-facing timeframe setting.
  (double, double)? previousHigherTimeframeRange(int i) {
    final day = DateTime.utc(
      candles[i].time.year,
      candles[i].time.month,
      candles[i].time.day,
    );
    final previousDay = day.subtract(const Duration(days: 1));
    var hi = -double.infinity;
    var lo = double.infinity;
    var found = false;
    for (var j = 0; j < i; j++) {
      final t = candles[j].time;
      if (t.year == previousDay.year &&
          t.month == previousDay.month &&
          t.day == previousDay.day) {
        found = true;
        hi = math.max(hi, candles[j].high);
        lo = math.min(lo, candles[j].low);
      }
    }
    return found ? (hi, lo) : null;
  }

  int premiumDiscountAt(int i) {
    final start = math.max(firstIndex, i - premiumLookback).toInt();
    if (i - start < 10) return 0;
    var hi = -double.infinity;
    var lo = double.infinity;
    for (var j = start; j < i; j++) {
      hi = math.max(hi, candles[j].high);
      lo = math.min(lo, candles[j].low);
    }
    final eq = (hi + lo) / 2;
    if (candles[i].close > eq) return 1;
    if (candles[i].close < eq) return -1;
    return 0;
  }

  /// Requires two nearby confirmed highs/lows, not just an isolated swing.
  int? precedingEqualLiquiditySweep(int direction, int k) {
    final start = math.max(firstIndex, k - sweepLookback).toInt();
    for (var s = k - 1; s >= start; s--) {
      final from = math.max(0, s - liquidityPoolLookback).toInt();
      if (s - from < 2) continue;
      final sweepAtr = candleAtr(s);
      final tolerance = equalToleranceAtr * sweepAtr;
      if (direction > 0) {
        for (var a = from; a < s - 1; a++) {
          for (var b = a + 1; b < s; b++) {
            if ((candles[a].low - candles[b].low).abs() > tolerance) continue;
            final level = (candles[a].low + candles[b].low) / 2;
            final depth = level - candles[s].low;
            if (depth >= minSweepDepthAtr * sweepAtr &&
                candles[s].low < level && candles[s].close > level) return s;
          }
        }
      } else {
        for (var a = from; a < s - 1; a++) {
          for (var b = a + 1; b < s; b++) {
            if ((candles[a].high - candles[b].high).abs() > tolerance) continue;
            final level = (candles[a].high + candles[b].high) / 2;
            final depth = candles[s].high - level;
            if (depth >= minSweepDepthAtr * sweepAtr &&
                candles[s].high > level && candles[s].close < level) return s;
          }
        }
      }
    }
    return null;
  }

  for (var i = firstIndex; i < end; i++) {
    final current = candles[i];
    final atrNow = candleAtr(i);

    for (final zone in zones) {
      if (zone.dead) continue;
      if (i - zone.bornIndex > maxZoneAge) {
        zone.dead = true;
        continue;
      }
      if (zone.direction > 0
          ? current.close < zone.bottom
          : current.close > zone.top) {
        zone.dead = true;
        continue;
      }
      final touched = current.low <= zone.top && current.high >= zone.bottom;
      if (!touched) continue;
      zone.dead = true;
      final midpoint = (zone.top + zone.bottom) / 2;
      final rejected = zone.direction > 0
          ? current.close > current.open && current.close >= midpoint
          : current.close < current.open && current.close <= midpoint;
      if (!rejected || atrNow <= 0) continue;

      final entry = current.close;
      final stop = zone.direction > 0
          ? zone.bottom - stopAtrBuffer * atrNow
          : zone.top + stopAtrBuffer * atrNow;
      final risk = (entry - stop) * zone.direction;
      if (risk <= 0 || risk > 4 * atrNow) continue;

      final overallTrend = overallTrendAt(i);
      final structure = structureAt(i);
      final pd = premiumDiscountAt(i);
      final htf = previousHigherTimeframeRange(i);
      final htfBias = htf == null
          ? 0
          : (current.close < (htf.$1 + htf.$2) / 2 ? -1 : 1);

      // Production mode keeps the core setup mandatory (equal-liquidity sweep,
      // BOS/displacement, FVG, OB, and retest). The legacy false value remains
      // a test-only escape hatch for the original synthetic fixtures.
      // Fixed confluence: every SMC component participates, but requiring all
      // of them simultaneously makes the indicator silent on most markets.
      // The threshold is fixed internally: four confirmations when both the
      // EMA200 and previous-day range agree, five when only one agrees.
      // It is intentionally not exposed as a user filter.
      final smcScore = (overallTrend == zone.direction ? 1 : 0) +
          (structure.internal == zone.direction ? 1 : 0) +
          (structure.swing == zone.direction || structure.choch == zone.direction ? 1 : 0) +
          (((zone.direction > 0 && pd < 0) || (zone.direction < 0 && pd > 0)) ? 1 : 0) +
          (htfBias == zone.direction ? 1 : 0) +
          (structure.choch == zone.direction ? 1 : 0) +
          1; // equal-liquidity sweep is guaranteed before a zone is created
      final trendAligned = overallTrend == zone.direction;
      final htfAligned = htfBias == zone.direction;
      final minimumConfluence = trendAligned && htfAligned ? 4 : 5;
      final smcOk = !requireTrendAlignment ||
          ((trendAligned || htfAligned) &&
              smcScore >= minimumConfluence &&
              structure.choch != -zone.direction);
      if (!smcOk) continue;

      out.add(AorSignal(
        index: i,
        direction: zone.direction,
        zoneIndex: zone.sourceIndex,
        overallTrend: overallTrend,
        marketStructure: structure.swing,
        internalStructure: structure.internal,
        choch: structure.choch,
        higherTimeframeBias: htfBias,
        premiumDiscount: pd,
        equalLiquidity: true,
        entry: entry,
        stopLoss: stop,
        takeProfit: entry + zone.direction * rewardRisk * risk,
        zoneTop: zone.top,
        zoneBottom: zone.bottom,
      ));
    }
    zones.removeWhere((zone) => zone.dead);

    final k = i - 1;
    if (k < bosLookback || atrValues[k].isNaN || atrValues[k] <= 0) continue;
    final body = (candles[k].close - candles[k].open).abs();
    if (body < minImpulseAtr * atrValues[k]) continue;

    var previousHigh = -double.infinity;
    var previousLow = double.infinity;
    for (var j = k - bosLookback; j < k; j++) {
      previousHigh = math.max(previousHigh, candles[j].high);
      previousLow = math.min(previousLow, candles[j].low);
    }
    final direction = candles[k].close > candles[k].open && candles[k].close > previousHigh
        ? 1
        : (candles[k].close < candles[k].open && candles[k].close < previousLow ? -1 : 0);
    if (direction == 0) continue;

    final sweep = precedingEqualLiquiditySweep(direction, k);
    if (sweep == null) continue;

    // Fixed strong-internal-break filter: the displacement must also break the
    // latest confirmed internal swing in its direction.
    final before = structureAt(k);
    final internalHighs = pivots(k, internalLeft, internalRight, true);
    final internalLows = pivots(k, internalLeft, internalRight, false);
    final internalBreak = direction > 0
        ? internalHighs.isNotEmpty && candles[k].close > internalHighs.last
        : internalLows.isNotEmpty && candles[k].close < internalLows.last;
    if (!internalBreak && requireTrendAlignment) continue;
    if (before.internal != 0 && before.internal != direction && requireTrendAlignment) continue;

    final fvgAtr = candleAtr(i);
    final fvgSize = direction > 0
        ? candles[i].low - candles[k - 1].high
        : candles[k - 1].low - candles[i].high;
    final hasFvg = direction > 0
        ? candles[i].low > candles[k - 1].high &&
            fvgSize >= minFvgAtr * fvgAtr && fvgSize <= maxFvgAtr * fvgAtr
        : candles[i].high < candles[k - 1].low &&
            fvgSize >= minFvgAtr * fvgAtr && fvgSize <= maxFvgAtr * fvgAtr;
    if (!hasFvg) continue;

    for (var j = k - 1; j >= math.max(0, k - obSearchBars); j--) {
      final opposite = direction > 0
          ? candles[j].close < candles[j].open
          : candles[j].close > candles[j].open;
      final obRange = candles[j].high - candles[j].low;
      if (!opposite || obRange <= 0 || obRange > maxObAtr * candleAtr(j)) continue;
      final sourceKey = j * 2 + (direction > 0 ? 1 : 0);
      if (seenSources.add(sourceKey)) {
        zones.add(_AorZone(
          bornIndex: i,
          direction: direction,
          sourceIndex: j,
          top: candles[j].high,
          bottom: candles[j].low,
        ));
      }
      break;
    }
  }
  return out;
}
