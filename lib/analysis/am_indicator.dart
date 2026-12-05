import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// AM: Awad Market / Candle-Range Supply & Demand.
/// A reference candle defines a range. AM waits for a sweep of one side,
/// reclaim of that range, and a directional confirmation before signalling.
class AmSignal {
  final int index;
  final int direction; // +1 buy, -1 sell
  final int rangeIndex;
  final double rangeTop;
  final double rangeBottom;
  final double demandTop;
  final double demandBottom;
  final double entry;
  final double stopLoss;
  final double takeProfit;

  const AmSignal({
    required this.index,
    required this.direction,
    required this.rangeIndex,
    required this.rangeTop,
    required this.rangeBottom,
    required this.demandTop,
    required this.demandBottom,
    required this.entry,
    required this.stopLoss,
    required this.takeProfit,
  });

  bool get isBuy => direction > 0;
}

/// Fixed CRT + supply/demand rules. No user-facing tuning controls are used.
/// Signals must agree with the 200-period EMA trend.
List<AmSignal> amSignals(
  List<Candle> candles, {
  double rewardRisk = 1.0,
  bool includeLastCandle = false,
}) {
  const atrPeriod = 14;
  const rangeLookback = 20;
  const maxReferenceRangeAtr = 1.8;
  const minSweepDepthAtr = 0.05;
  // A small safety buffer keeps the stop beyond the sweep without making
  // normal CRT trades excessively wide.
  const stopBufferAtr = 0.05;

  final n = candles.length;
  final out = <AmSignal>[];
  if (n < 40 || rewardRisk <= 0) return out;
  final av = atr(candles, atrPeriod);
  final ema200 = ema([for (final candle in candles) candle.close], 200);
  final end = includeLastCandle ? n : n - 1;
  final usedRanges = <int>{};

  double aOf(int i) {
    final v = av[i];
    if (v.isFinite && v > 0) return v;
    return math.max(candles[i].high - candles[i].low, 0.0);
  }

  for (var i = 2; i < end; i++) {
    final sweep = candles[i - 1];
    final confirm = candles[i];
    if (!ema200[i].isFinite) continue;
    final rangeIndex = i - 2;
    final range = candles[rangeIndex];
    final rangeAtr = aOf(rangeIndex);
    if (rangeAtr <= 0 || range.high - range.low > maxReferenceRangeAtr * rangeAtr) continue;
    if (rangeIndex < rangeLookback) continue;

    var priorHigh = -double.infinity;
    var priorLow = double.infinity;
    for (var j = rangeIndex - rangeLookback; j < rangeIndex; j++) {
      priorHigh = math.max(priorHigh, candles[j].high);
      priorLow = math.min(priorLow, candles[j].low);
    }
    // The reference range must be locally meaningful, not an ordinary candle
    // buried inside a larger range.
    if (range.high <= priorHigh && range.low >= priorLow) continue;

    final sweepAtr = aOf(i - 1);
    final midpoint = (range.high + range.low) / 2;
    final sweptLow = sweep.low < range.low &&
        range.low - sweep.low >= minSweepDepthAtr * sweepAtr &&
        sweep.close > range.low;
    final sweptHigh = sweep.high > range.high &&
        sweep.high - range.high >= minSweepDepthAtr * sweepAtr &&
        sweep.close < range.high;

    int direction;
    if (sweptLow && confirm.close > confirm.open && confirm.close > midpoint) {
      direction = 1;
    } else if (sweptHigh && confirm.close < confirm.open && confirm.close < midpoint) {
      direction = -1;
    } else {
      continue;
    }
    if ((direction > 0 && confirm.close < ema200[i]) ||
        (direction < 0 && confirm.close > ema200[i])) {
      continue;
    }
    if (!usedRanges.add(rangeIndex)) continue;

    final demandTop = midpoint;
    final demandBottom = range.low;
    final supplyTop = range.high;
    final supplyBottom = midpoint;
    final buffer = stopBufferAtr * sweepAtr;
    final entry = confirm.close;
    final stop = direction > 0 ? sweep.low - buffer : sweep.high + buffer;
    final risk = (entry - stop) * direction;
    if (risk <= 0 || risk > 4 * sweepAtr) continue;

    out.add(AmSignal(
      index: i,
      direction: direction,
      rangeIndex: rangeIndex,
      rangeTop: range.high,
      rangeBottom: range.low,
      demandTop: direction > 0 ? demandTop : supplyTop,
      demandBottom: direction > 0 ? demandBottom : supplyBottom,
      entry: entry,
      stopLoss: stop,
      takeProfit: entry + direction * rewardRisk * risk,
    ));
  }
  return out;
}
