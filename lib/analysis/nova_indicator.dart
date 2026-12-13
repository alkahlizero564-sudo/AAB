import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// NOVA: a high-confluence signal paired with the continuous NOVA FLOW channel.
class NovaSignal {
  final int index;
  final int direction;
  final int sweepIndex;
  final double entry;
  final double stopLoss;
  final double tp1;
  final double tp2;
  final double tp3;
  final double confidence;
  final double sweepLevel;
  final double rangeTop;
  final double rangeBottom;

  const NovaSignal({
    required this.index,
    required this.direction,
    required this.sweepIndex,
    required this.entry,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.confidence,
    required this.sweepLevel,
    required this.rangeTop,
    required this.rangeBottom,
  });

  bool get isBuy => direction > 0;

  /// Backward-compatible alias: the former single target is now TP2.
  double get takeProfit => tp2;
}

class NovaChannelPoint {
  final double center;
  final double upper;
  final double lower;
  final int direction;
  final double pressure;

  const NovaChannelPoint(this.center, this.upper, this.lower, this.direction, this.pressure);
}

/// NOVA FLOW: a rolling price-balance envelope whose width responds to true
/// range and whose center responds to the recent flow slope.
List<NovaChannelPoint> novaChannel(List<Candle> candles) {
  const length = 34;
  const slopeBars = 8;
  final out = List<NovaChannelPoint>.filled(
    candles.length,
    const NovaChannelPoint(double.nan, double.nan, double.nan, 0, 0),
  );
  if (candles.length < length + slopeBars) return out;
  final av = atr(candles, 14);
  for (var i = length - 1 + slopeBars; i < candles.length; i++) {
    var hi = -double.infinity;
    var lo = double.infinity;
    var rangeSum = 0.0;
    for (var j = i - length + 1; j <= i; j++) {
      hi = math.max(hi, candles[j].high);
      lo = math.min(lo, candles[j].low);
      rangeSum += candles[j].high - candles[j].low;
    }
    final center = (hi + lo) / 2;
    final oldCenterIndex = math.max(length - 1, i - slopeBars);
    var oldHi = -double.infinity;
    var oldLo = double.infinity;
    for (var j = oldCenterIndex - length + 1; j <= oldCenterIndex; j++) {
      oldHi = math.max(oldHi, candles[j].high);
      oldLo = math.min(oldLo, candles[j].low);
    }
    final slope = center - (oldHi + oldLo) / 2;
    final baseAtr = av[i].isFinite && av[i] > 0 ? av[i] : rangeSum / length;
    final width = baseAtr * 1.15 + slope.abs() * 1.8;
    final pressure = width <= 0 ? 0.0 : ((candles[i].close - center) / width).clamp(-1.0, 1.0).toDouble();
    final direction = slope > baseAtr * 0.08 ? 1 : slope < -baseAtr * 0.08 ? -1 : 0;
    out[i] = NovaChannelPoint(center, center + width, center - width, direction, pressure);
  }
  return out;
}

/// Fixed confluence rules; there are intentionally no user-facing knobs.
/// NOVA requires the natural sequence: liquidity sweep, displacement, then a
/// confirmation close with trend alignment. The final candle is excluded by default.
List<NovaSignal> novaSignals(
  List<Candle> candles, {
  double rewardRisk = 1.5,
  double tp1RewardRisk = 1.0,
  double tp3RewardRisk = 2.0,
  bool includeLastCandle = false,
}) {
  const atrPeriod = 14;
  const fastPeriod = 50;
  const slowPeriod = 200;
  const sweepLookback = 12;
  const minSweepAtr = 0.15;
  const minBodyAtr = 0.85;
  const stopBufferAtr = 0.08;

  final n = candles.length;
  final out = <NovaSignal>[];
  if (n < slowPeriod + sweepLookback + 5 || rewardRisk <= 0) return out;
  final av = atr(candles, atrPeriod);
  final closes = [for (final x in candles) x.close];
  final fast = ema(closes, fastPeriod);
  final slow = ema(closes, slowPeriod);
  final end = includeLastCandle ? n : n - 1;
  var lastSignal = -1000;

  double a(int i) {
    final v = av[i];
    return v.isFinite && v > 0 ? v : math.max(candles[i].high - candles[i].low, 0.0);
  }

  for (var i = slowPeriod + sweepLookback + 2; i < end; i++) {
    final c = candles[i];
    // The event sequence is deliberately ordered: sweep -> impulse -> confirm.
    final sweepIndex = i - 2;
    final impulseIndex = i - 1;
    final sweep = candles[sweepIndex];
    final impulse = candles[impulseIndex];
    if (!fast[i].isFinite || !slow[i].isFinite) continue;
    final atrNow = a(i);
    if (atrNow <= 0) continue;

    var priorHigh = -double.infinity;
    var priorLow = double.infinity;
    for (var j = sweepIndex - sweepLookback; j < sweepIndex; j++) {
      priorHigh = math.max(priorHigh, candles[j].high);
      priorLow = math.min(priorLow, candles[j].low);
    }
    final bullishSweep = sweep.low < priorLow &&
        priorLow - sweep.low >= minSweepAtr * a(sweepIndex) &&
        sweep.close > priorLow;
    final bearishSweep = sweep.high > priorHigh &&
        sweep.high - priorHigh >= minSweepAtr * a(sweepIndex) &&
        sweep.close < priorHigh;
    final impulseBody = (impulse.close - impulse.open).abs();
    final bullishImpulse = impulse.close > impulse.open && impulseBody >= minBodyAtr * a(impulseIndex);
    final bearishImpulse = impulse.close < impulse.open && impulseBody >= minBodyAtr * a(impulseIndex);

    int direction;
    if (bullishSweep && bullishImpulse && c.close > c.open &&
        c.close > impulse.high && c.close > fast[i] && fast[i] > slow[i]) {
      direction = 1;
    } else if (bearishSweep && bearishImpulse && c.close < c.open &&
        c.close < impulse.low && c.close < fast[i] && fast[i] < slow[i]) {
      direction = -1;
    } else {
      continue;
    }
    if (i - lastSignal < 8) continue;

    final level = direction > 0 ? priorLow : priorHigh;
    final stop = direction > 0 ? sweep.low - stopBufferAtr * a(sweepIndex) : sweep.high + stopBufferAtr * a(sweepIndex);
    final entry = c.close;
    final risk = (entry - stop) * direction;
    if (risk <= 0 || risk > 3.5 * atrNow) continue;
    lastSignal = i;
    final tp1 = entry + direction * tp1RewardRisk * risk;
    final tp2 = entry + direction * rewardRisk * risk;
    final tp3 = entry + direction * tp3RewardRisk * risk;

    final trendScore = ((direction > 0 && fast[i] > slow[i]) || (direction < 0 && fast[i] < slow[i])) ? 25 : 0;
    final sweepScore = ((direction > 0 && sweep.close > level) || (direction < 0 && sweep.close < level)) ? 25 : 0;
    final impulseScore = impulseBody >= 1.2 * a(impulseIndex) ? 25 : 18;
    final confirmationScore = ((direction > 0 && c.close > impulse.high) || (direction < 0 && c.close < impulse.low)) ? 25 : 0;

    out.add(NovaSignal(
      index: i,
      direction: direction,
      sweepIndex: sweepIndex,
      entry: entry,
      stopLoss: stop,
      tp1: tp1,
      tp2: tp2,
      tp3: tp3,
      confidence:
          (trendScore + sweepScore + impulseScore + confirmationScore)
              .toDouble(),
      sweepLevel: level,
      rangeTop: priorHigh,
      rangeBottom: priorLow,
    ));
  }
  return out;
}
