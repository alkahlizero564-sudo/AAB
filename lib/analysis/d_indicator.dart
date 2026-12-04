import 'dart:math' as math;

import '../models.dart';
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
  final List<double> emaFast;
  final List<double> emaSlow;
  final List<int> trend;
  final List<DTrade> trades;

  const DResult(this.emaFast, this.emaSlow, this.trend, this.trades);
}

/// D: EMA trend + RSI/ADX gates + confirmed swing breakouts + ATR risk levels.
/// Signals are emitted only for completed candles; the last (live) candle is excluded.
DResult buildD(List<Candle> candles) {
  const fastLen = 21;
  const slowLen = 55;
  const slopeBars = 5;
  const diLen = 14;
  const adxMin = 20.0;
  const rsiLen = 14;
  const pivotLeft = 3;
  const pivotRight = 3;
  const atrLen = 14;
  const stopAtr = 1.5;
  const target1R = 1.0;
  const target2R = 2.0;
  const failWindow = 5;

  final n = candles.length;
  if (n == 0) return const DResult([], [], [], []);
  final closes = candles.map((x) => x.close).toList();
  final fast = ema(closes, fastLen);
  final slow = ema(closes, slowLen);
  final mom = rsi(closes, rsiLen);
  final strength = adxCalc(candles, diLen).adx;
  final ranges = atr(candles, atrLen);
  final trend = List<int>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    if (i < slopeBars || fast[i].isNaN || slow[i].isNaN || slow[i - slopeBars].isNaN) continue;
    final slope = slow[i] - slow[i - slopeBars];
    if (fast[i] > slow[i] && closes[i] > slow[i] && slope > 0) {
      trend[i] = 1;
    } else if (fast[i] < slow[i] && closes[i] < slow[i] && slope < 0) {
      trend[i] = -1;
    }
  }

  final trades = <DTrade>[];
  var swingHigh = double.nan;
  var swingLow = double.nan;
  var previousBarSwingHigh = double.nan;
  var previousBarSwingLow = double.nan;
  var tradeDir = 0;
  DTrade? active;
  var activeBreakDir = 0;
  var activeBreakLevel = double.nan;
  var breakoutBar = -1;
  final completedEnd = n - 2; // n-1 is live/unconfirmed in this app.

  for (var i = 1; i <= completedEnd; i++) {
    final directionAtStart = tradeDir;
    final close = closes[i];
    final priorHigh = swingHigh;
    final priorLow = swingLow;

    // Confirmed failed breakout tracking, matching the Pine model's close-based rule.
    if (activeBreakDir != 0 && breakoutBar >= 0 && i > breakoutBar) {
      final failed = activeBreakDir > 0 ? close < activeBreakLevel : close > activeBreakLevel;
      if (i <= breakoutBar + failWindow && failed) {
        activeBreakDir = 0;
      } else if (i > breakoutBar + failWindow) {
        activeBreakDir = 0;
      }
    }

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

    final crossedHigh = !priorHigh.isNaN && !previousBarSwingHigh.isNaN &&
        closes[i - 1] <= previousBarSwingHigh && close > priorHigh;
    final crossedLow = !priorLow.isNaN && !previousBarSwingLow.isNaN &&
        closes[i - 1] >= previousBarSwingLow && close < priorLow;
    if (directionAtStart == 0 && tradeDir == 0 && !ranges[i].isNaN && !strength[i].isNaN &&
        strength[i] >= adxMin && !mom[i].isNaN) {
      if (trend[i] == 1 && mom[i] > 50 && crossedHigh) {
        final risk = ranges[i] * stopAtr;
        active = DTrade(i: i, dir: 1, entry: close, initialStop: close - risk,
            target1: close + risk * target1R, target2: close + risk * target2R);
        trades.add(active);
        tradeDir = 1;
        activeBreakDir = 1;
        activeBreakLevel = priorHigh;
        breakoutBar = i;
      } else if (trend[i] == -1 && mom[i] < 50 && crossedLow) {
        final risk = ranges[i] * stopAtr;
        active = DTrade(i: i, dir: -1, entry: close, initialStop: close + risk,
            target1: close - risk * target1R, target2: close - risk * target2R);
        trades.add(active);
        tradeDir = -1;
        activeBreakDir = -1;
        activeBreakLevel = priorLow;
        breakoutBar = i;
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
    previousBarSwingHigh = priorHigh;
    previousBarSwingLow = priorLow;
  }

  // Guard against invalid prices from malformed input without altering valid trades.
  trades.removeWhere((t) => !t.entry.isFinite || !t.initialStop.isFinite ||
      !math.min(t.target1, t.target2).isFinite);
  return DResult(fast, slow, trend, trades);
}
