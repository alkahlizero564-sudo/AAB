import 'dart:math' as math;

import '../models.dart';

/// AAB Vision: reads the red/green continuous price path from OHLC candles.
/// Signals are confirmed only after a candle closes; backtests enter next open.
class VisionTrade {
  final int signalIndex;
  final int entryIndex;
  final int direction; // +1 buy, -1 sell
  final double entry, stopLoss, tp1, tp2, tp3, atr;
  final int exitIndex;
  final double resultR;
  final String exitReason;

  const VisionTrade({
    required this.signalIndex,
    required this.entryIndex,
    required this.direction,
    required this.entry,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.atr,
    this.exitIndex = -1,
    this.resultR = 0,
    this.exitReason = 'OPEN',
  });

  bool get isBuy => direction > 0;
  bool get isClosed => exitIndex >= 0;
}

class VisionStats {
  final int trades, wins, losses;
  final double winRate, netR, avgR, profitFactor, maxDrawdownR;
  const VisionStats({
    required this.trades,
    required this.wins,
    required this.losses,
    required this.winRate,
    required this.netR,
    required this.avgR,
    required this.profitFactor,
    required this.maxDrawdownR,
  });
}

class VisionResult {
  final List<double> path;
  final List<int> pathDirection;
  final List<VisionTrade> trades;
  final VisionTrade? latestSignal;
  final VisionStats stats;
  const VisionResult(this.path, this.pathDirection, this.trades, this.latestSignal, this.stats);
}

double _emaAt(List<double> values, int i, int period) {
  if (i < period - 1) return double.nan;
  final alpha = 2.0 / (period + 1);
  var value = values[i - period + 1];
  for (var j = i - period + 2; j <= i; j++) {
    value = values[j] * alpha + value * (1 - alpha);
  }
  return value;
}

double _atrAt(List<Candle> c, int i, int period) {
  if (i < period) return double.nan;
  var sum = 0.0;
  for (var j = i - period + 1; j <= i; j++) {
    final prev = c[j - 1].close;
    sum += math.max(c[j].high - c[j].low,
        math.max((c[j].high - prev).abs(), (c[j].low - prev).abs()));
  }
  return sum / period;
}

/// Calculates the path, trade signals and a conservative historical simulation.
/// If SL and TP are both touched in one candle, SL is counted first.
VisionResult buildVision(List<Candle> candles) {
  const fastPeriod = 8, slowPeriod = 21, atrPeriod = 14;
  const stopAtr = 1.25, minSlopeAtr = 0.035;
  final n = candles.length;
  final closes = candles.map((e) => e.close).toList(growable: false);
  final path = List<double>.filled(n, double.nan);
  final dirs = List<int>.filled(n, 0);
  final signals = <VisionTrade>[];

  for (var i = 0; i < n; i++) {
    final fast = _emaAt(closes, i, fastPeriod);
    final slow = _emaAt(closes, i, slowPeriod);
    // The visual trace follows the actual close-to-close price path; EMA is used only for signal interpretation.
    path[i] = closes[i];
    if (i > 0) dirs[i] = closes[i] >= closes[i - 1] ? 1 : -1;
    if (i < slowPeriod + 1) continue;

    final prevFast = _emaAt(closes, i - 1, fastPeriod);
    final prevSlow = _emaAt(closes, i - 1, slowPeriod);
    final atr = _atrAt(candles, i, atrPeriod);
    if (!atr.isFinite || atr <= 0) continue;
    final slope = (fast - prevFast) / atr;
    final priorGap = prevFast - prevSlow;
    final gap = fast - slow;
    final buy = priorGap <= 0 && gap > 0 && slope >= minSlopeAtr &&
        candles[i].close > candles[i].open;
    final sell = priorGap >= 0 && gap < 0 && slope <= -minSlopeAtr &&
        candles[i].close < candles[i].open;
    if (!buy && !sell) continue;

    final direction = buy ? 1 : -1;
    final entryIndex = i + 1;
    if (entryIndex >= n) continue;
    final entry = candles[entryIndex].open;
    final risk = atr * stopAtr;
    final stop = entry - direction * risk;
    signals.add(VisionTrade(
      signalIndex: i,
      entryIndex: entryIndex,
      direction: direction,
      entry: entry,
      stopLoss: stop,
      tp1: entry + direction * risk,
      tp2: entry + direction * risk * 2,
      tp3: entry + direction * risk * 3,
      atr: atr,
    ));
  }

  // One position at a time. Resolve at TP1 or SL, use TP1 (1R) for stable
  // comparable statistics; TP2/TP3 remain chart targets for manual management.
  final closed = <VisionTrade>[];
  var availableFrom = 0;
  var equity = 0.0, peak = 0.0, maxDd = 0.0;
  var wins = 0, losses = 0, grossWin = 0.0, grossLoss = 0.0;
  for (final s in signals) {
    if (s.entryIndex < availableFrom) continue;
    var exitIndex = -1;
    var resultR = 0.0;
    var reason = 'OPEN';
    for (var j = s.entryIndex; j < n; j++) {
      final bar = candles[j];
      final hitStop = s.isBuy ? bar.low <= s.stopLoss : bar.high >= s.stopLoss;
      final hitTarget = s.isBuy ? bar.high >= s.tp1 : bar.low <= s.tp1;
      if (hitStop) {
        exitIndex = j;
        resultR = -1;
        reason = 'SL';
        break;
      }
      if (hitTarget) {
        exitIndex = j;
        resultR = 1;
        reason = 'TP1';
        break;
      }
    }
    if (exitIndex < 0) continue; // exclude unresolved/open trades from stats
    final trade = VisionTrade(
      signalIndex: s.signalIndex,
      entryIndex: s.entryIndex,
      direction: s.direction,
      entry: s.entry,
      stopLoss: s.stopLoss,
      tp1: s.tp1,
      tp2: s.tp2,
      tp3: s.tp3,
      atr: s.atr,
      exitIndex: exitIndex,
      resultR: resultR,
      exitReason: reason,
    );
    closed.add(trade);
    availableFrom = exitIndex + 1;
    equity += resultR;
    peak = math.max(peak, equity);
    maxDd = math.max(maxDd, peak - equity);
    if (resultR > 0) {
      wins++;
      grossWin += resultR;
    } else {
      losses++;
      grossLoss += resultR.abs();
    }
  }
  final count = closed.length;
  final net = wins - losses.toDouble();
  final stats = VisionStats(
    trades: count,
    wins: wins,
    losses: losses,
    winRate: count == 0 ? 0 : wins / count,
    netR: net,
    avgR: count == 0 ? 0 : net / count,
    profitFactor: grossLoss == 0 ? (grossWin > 0 ? double.infinity : 0) : grossWin / grossLoss,
    maxDrawdownR: maxDd,
  );
  return VisionResult(path, dirs, closed, signals.isEmpty ? null : signals.last, stats);
}
