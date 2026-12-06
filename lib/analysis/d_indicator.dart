import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'indicators.dart';

/// A confirmed D trade. Prices are chart levels, not guaranteed execution fills.
class DTrade {
  final int i;
  final int dir;
  final double entry;
  final double initialStop;
  final double target1;
  final double target2;
  int stopI;
  double activeStop;
  int targetStage = 0;
  int exitI = -1;
  String exitReason = '';

  DTrade({
    required this.i,
    required this.dir,
    required this.entry,
    required this.initialStop,
    required this.target1,
    required this.target2,
  })  : stopI = i,
        activeStop = initialStop;
}

class DResult {
  final List<double> eproAverage;
  final List<int> trend;
  final List<DTrade> trades;

  const DResult(this.eproAverage, this.trend, this.trades);
}

/// D: EPRO price-cross entries + trend-aware exits + ATR risk levels.
/// Signals are emitted only for completed candles; the last (live) candle is excluded.
DResult buildD(List<Candle> candles) {
  const slopeBars = 5;
  const minEfficiency = 0.15;
  const cooldownBars = 6;
  const rsiLen = 14;
  const pivotLeft = 3;
  const pivotRight = 3;
  const atrLen = 14;
  const stopAtr = 1.5;
  const target1R = 1.0;
  const target2R = 2.0;

  final n = candles.length;
  if (n == 0) return const DResult([], [], []);
  final closes = candles.map((x) => x.close).toList();
  final epro = buildEpro(candles);
  final average = epro.average;
  final mom = rsi(closes, rsiLen);
  final ranges = atr(candles, atrLen);
  final trend = List<int>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    if (i < slopeBars || average[i].isNaN || average[i - slopeBars].isNaN ||
        !epro.efficiencyRatio[i].isFinite ||
        epro.efficiencyRatio[i] < minEfficiency) continue;
    final slope = average[i] - average[i - slopeBars];
    if (slope > 0) {
      trend[i] = 1;
    } else if (slope < 0) {
      trend[i] = -1;
    }
  }

  final trades = <DTrade>[];
  var swingHigh = double.nan;
  var swingLow = double.nan;
  var tradeDir = 0;
  var cooldownUntil = -1;
  DTrade? active;
  final completedEnd = n - 2; // n-1 is live/unconfirmed in this app.

  for (var i = 1; i <= completedEnd; i++) {
    final close = closes[i];
    final priorHigh = swingHigh;
    final priorLow = swingLow;
    final wasActive = active != null;

    if (tradeDir == 1 && active != null) {
      if (candles[i].low <= active.activeStop) {
        active.exitI = i;
        active.exitReason = active.targetStage > 0 ? 'وقف التعادل' : 'وقف';
        tradeDir = 0;
        active = null;
      } else {
        if (active.targetStage == 0 && candles[i].high >= active.target1) {
          active.targetStage = 1;
          active.activeStop = active.entry;
          active.stopI = i;
        }
        if (tradeDir == 1 && candles[i].high >= active.target2) {
          active.exitI = i;
          active.exitReason = 'الهدف 2';
          tradeDir = 0;
          active = null;
        }
        if (tradeDir == 1 && ((trend[i] == -1 && !mom[i].isNaN && mom[i] < 50) ||
            (!priorLow.isNaN && close < priorLow))) {
          active!.exitI = i;
          active!.exitReason = 'خروج اتجاه/هيكل';
          tradeDir = 0;
          active = null;
        }
      }
    } else if (tradeDir == -1 && active != null) {
      if (candles[i].high >= active.activeStop) {
        active.exitI = i;
        active.exitReason = active.targetStage > 0 ? 'وقف التعادل' : 'وقف';
        tradeDir = 0;
        active = null;
      } else {
        if (active.targetStage == 0 && candles[i].low <= active.target1) {
          active.targetStage = 1;
          active.activeStop = active.entry;
          active.stopI = i;
        }
        if (tradeDir == -1 && candles[i].low <= active.target2) {
          active.exitI = i;
          active.exitReason = 'الهدف 2';
          tradeDir = 0;
          active = null;
        }
        if (tradeDir == -1 && ((trend[i] == 1 && !mom[i].isNaN && mom[i] > 50) ||
            (!priorHigh.isNaN && close > priorHigh))) {
          active!.exitI = i;
          active!.exitReason = 'خروج اتجاه/هيكل';
          tradeDir = 0;
          active = null;
        }
      }
    }

    if (wasActive && active == null) cooldownUntil = i + cooldownBars;

    final eproSlope = i >= slopeBars && average[i].isFinite &&
            average[i - slopeBars].isFinite
        ? average[i] - average[i - slopeBars]
        : double.nan;
    final validEproContext = epro.efficiencyRatio[i].isFinite &&
        epro.efficiencyRatio[i] >= minEfficiency && eproSlope.isFinite;
    final crossUp = validEproContext && !average[i - 1].isNaN &&
        !average[i].isNaN && closes[i - 1] <= average[i - 1] &&
        closes[i] > average[i] && eproSlope >= 0;
    final crossDown = validEproContext && !average[i - 1].isNaN &&
        !average[i].isNaN && closes[i - 1] >= average[i - 1] &&
        closes[i] < average[i] && eproSlope <= 0;

    // An opposite EPRO crossover closes the prior virtual trade at this candle's close.
    // The new BUY/SELL marker is placed on this confirmed crossover candle.
    final reversesTrade = (tradeDir == 1 && crossDown) || (tradeDir == -1 && crossUp);
    if (reversesTrade && active != null) {
      active.exitI = i;
      active.exitReason = 'تقاطع عكسي';
      tradeDir = 0;
      active = null;
    }

    if (tradeDir == 0 && i >= cooldownUntil && !ranges[i].isNaN) {
      if (crossUp) {
        final risk = ranges[i] * stopAtr;
        active = DTrade(i: i, dir: 1, entry: close, initialStop: close - risk,
            target1: close + risk * target1R, target2: close + risk * target2R);
        trades.add(active);
        tradeDir = 1;
      } else if (crossDown) {
        final risk = ranges[i] * stopAtr;
        active = DTrade(i: i, dir: -1, entry: close, initialStop: close + risk,
            target1: close - risk * target1R, target2: close - risk * target2R);
        trades.add(active);
        tradeDir = -1;
      }
    }

    // Publish pivots after this bar has used the previously confirmed levels.
    final p = i - pivotRight;
    if (p >= pivotLeft) {
      var isHigh = true;
      var isLow = true;
      for (var j = p - pivotLeft; j <= p + pivotRight; j++) {
        if (j == p) continue;
        if (candles[j].high >= candles[p].high) isHigh = false;
        if (candles[j].low <= candles[p].low) isLow = false;
      }
      if (isHigh) swingHigh = candles[p].high;
      if (isLow) swingLow = candles[p].low;
    }
  }

  // Guard against invalid prices from malformed input without altering valid trades.
  trades.removeWhere((t) => !t.entry.isFinite || !t.initialStop.isFinite ||
      !math.min(t.target1, t.target2).isFinite);
  return DResult(average, trend, trades);
}
