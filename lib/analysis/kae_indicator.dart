import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// KAE: Kinetic Absorption & Expansion indicator.
///
/// Combines three original components on closed candles:
/// 1. Directional Candle Pressure (CLV * body efficiency * relative volume).
/// 2. Volatility-normalized Kinetic Velocity (EMA of ATR-scaled returns).
/// 3. Compression-Expansion Regime (fast ATR / slow ATR ratio).
///
/// All calculations are strictly causal (no future-bar lookahead) and ignore
/// the unconfirmed final candle by default ([includeLastCandle] = false).
class KaeSignal {
  final int index;
  final int direction; // +1 = buy, -1 = sell
  final double score; // -100..+100
  final double trigger; // smoothed signal line
  final double kinetic; // normalized kinetic velocity
  final double absorption; // absorption divergence
  final double compressionRatio; // fastATR / slowATR
  final double entry;
  final double stopLoss;
  final double tp1;
  final double tp2;

  const KaeSignal({
    required this.index,
    required this.direction,
    required this.score,
    required this.trigger,
    required this.kinetic,
    required this.absorption,
    required this.compressionRatio,
    required this.entry,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
  });

  bool get isBuy => direction > 0;
}

class KaeSeries {
  final List<double> score; // -100..+100
  final List<double> trigger; // EMA of score
  final List<double> kinetic;
  final List<double> absorption;
  final List<double> compressionRatio;
  final List<KaeSignal> signals;

  const KaeSeries({
    required this.score,
    required this.trigger,
    required this.kinetic,
    required this.absorption,
    required this.compressionRatio,
    required this.signals,
  });
}

double _tanh(double x) {
  if (x > 20) return 1.0;
  if (x < -20) return -1.0;
  final e2x = math.exp(2 * x);
  return (e2x - 1) / (e2x + 1);
}

/// Computes the full KAE series and discrete entry signals.
KaeSeries computeKae(
  List<Candle> candles, {
  int kineticPeriod = 14,
  int triggerPeriod = 5,
  int fastAtrPeriod = 5,
  int slowAtrPeriod = 20,
  int trendPeriod = 50,
  double scoreThreshold = 24.0,
  double minCompression = 0.95,
  double minTrendSlopeAtr = 0.12,
  double stopAtrBuffer = 0.9,
  double minRiskAtr = 1.3,
  double tp1Ratio = 1.2,
  double tp2Ratio = 2.0,
  int cooldownBars = 8,
  bool requireTrendAlignment = true,
  bool includeLastCandle = false,
}) {
  final n = candles.length;
  final empty = KaeSeries(
    score: List<double>.filled(n, double.nan),
    trigger: List<double>.filled(n, double.nan),
    kinetic: List<double>.filled(n, double.nan),
    absorption: List<double>.filled(n, double.nan),
    compressionRatio: List<double>.filled(n, double.nan),
    signals: const [],
  );

  final minBars = math.max(slowAtrPeriod, requireTrendAlignment ? trendPeriod + 5 : 20) + 5;
  if (n < minBars ||
      kineticPeriod < 2 ||
      triggerPeriod < 1 ||
      fastAtrPeriod < 1 ||
      slowAtrPeriod <= fastAtrPeriod) {
    return empty;
  }

  final closes = candles.map((c) => c.close).toList(growable: false);
  final volumes = candles.map((c) => c.volume).toList(growable: false);

  final atrFast = atr(candles, fastAtrPeriod);
  final atrSlow = atr(candles, slowAtrPeriod);
  final volSma = sma(volumes, slowAtrPeriod);
  final fastTrendEma = ema(closes, 20);
  final trendEma = requireTrendAlignment ? ema(closes, trendPeriod) : const <double>[];

  final pressure = List<double>.filled(n, 0.0);
  final normImpulse = List<double>.filled(n, 0.0);
  final compRatio = List<double>.filled(n, double.nan);

  const eps = 1e-9;

  for (var i = 0; i < n; i++) {
    final c = candles[i];
    final range = math.max(c.high - c.low, eps);
    final clv = ((c.close - c.low) - (c.high - c.close)) / range;
    final eff = (c.close - c.open).abs() / range;

    var relVol = 1.0;
    if (i < volSma.length && !volSma[i].isNaN && volSma[i] > 0 && c.volume > 0) {
      relVol = 1.0 + 0.5 * _tanh((c.volume / volSma[i]) - 1.0);
    }

    pressure[i] = clv * (0.5 + 0.5 * eff) * relVol;

    final aSlow = atrSlow[i];
    final aFast = atrFast[i];
    if (!aSlow.isNaN && aSlow > eps && !aFast.isNaN) {
      compRatio[i] = aFast / aSlow;
    }

    if (i > 0 && !aSlow.isNaN && aSlow > eps) {
      final delta = (c.close - candles[i - 1].close) / aSlow;
      normImpulse[i] = delta * (0.5 + 0.5 * eff);
    }
  }

  final kineticEma = ema(normImpulse, kineticPeriod);
  final pressureEma = ema(pressure, triggerPeriod);

  final score = List<double>.filled(n, double.nan);
  final absorption = List<double>.filled(n, double.nan);

  for (var i = 0; i < n; i++) {
    final k = kineticEma[i];
    final p = pressureEma[i];
    if (!k.isNaN && !p.isNaN) {
      final absVal = p - k;
      absorption[i] = absVal;
      score[i] = 100.0 * _tanh(1.2 * k + 0.8 * absVal);
    }
  }

  // Compute trigger EMA starting from first valid score index.
  final trigger = List<double>.filled(n, double.nan);
  final firstValid = score.indexWhere((v) => !v.isNaN);
  if (firstValid >= 0 && n - firstValid >= triggerPeriod) {
    final validSlice = score.sublist(firstValid);
    final trigSlice = ema(validSlice, triggerPeriod);
    for (var j = 0; j < trigSlice.length; j++) {
      trigger[firstValid + j] = trigSlice[j];
    }
  }

  final signals = <KaeSignal>[];
  final lastBar = includeLastCandle ? n - 1 : n - 2;
  var lastSignalBar = -cooldownBars - 1;
  const slopeLag = 5;

  for (var i = math.max(slopeLag, firstValid + triggerPeriod + 1); i <= lastBar; i++) {
    if (i - lastSignalBar < cooldownBars) continue;

    final sNow = score[i];
    final sPrev = score[i - 1];
    final sPrev2 = score[i - 2];
    final tNow = trigger[i];
    final tPrev = trigger[i - 1];
    final tPrev2 = trigger[i - 2];
    final kNow = kineticEma[i];
    final kPrev = kineticEma[i - 1];
    final aNow = absorption[i];
    final crNow = compRatio[i];
    final atrNow = atrSlow[i];
    final ema20Now = fastTrendEma[i];
    final ema20Lag = fastTrendEma[i - 3];

    if ([sNow, sPrev, sPrev2, tNow, tPrev, tPrev2, kNow, kPrev, aNow, crNow, atrNow, ema20Now, ema20Lag]
        .any((v) => v.isNaN)) {
      continue;
    }
    if (atrNow <= eps) continue;

    // Check recent compression or active expansion.
    var recentCompressed = false;
    final lookbackStart = math.max(0, i - 5);
    for (var j = lookbackStart; j <= i; j++) {
      if (!compRatio[j].isNaN && compRatio[j] <= minCompression) {
        recentCompressed = true;
        break;
      }
    }
    final c = candles[i];
    final range = math.max(c.high - c.low, eps);
    final clv = ((c.close - c.low) - (c.high - c.close)) / range;
    final trNow = math.max(
      range,
      math.max(
        (c.high - candles[i - 1].close).abs(),
        (c.low - candles[i - 1].close).abs(),
      ),
    );
    final activeExpansion = crNow >= 0.85 && trNow >= 0.75 * atrNow;
    if (!recentCompressed && !activeExpansion) continue;

    // Anti-chase guard: avoid entering right after an exhausted spike candle
    // or when price is already stretched > 2.0 ATR away from EMA 20.
    if (trNow > 1.85 * atrNow) continue;
    if ((c.close - ema20Now).abs() > 2.0 * atrNow) continue;

    final bullCross = (sPrev <= tPrev && sNow > tNow) ||
        (sPrev2 <= tPrev2 && sPrev > tPrev && sNow > tNow && sPrev < scoreThreshold);
    final bearCross = (sPrev >= tPrev && sNow < tNow) ||
        (sPrev2 >= tPrev2 && sPrev < tPrev && sNow < tNow && sPrev > -scoreThreshold);

    var trendOkBull = true;
    var trendOkBear = true;
    if (requireTrendAlignment) {
      final emaNow = trendEma[i];
      final emaLag = trendEma[i - slopeLag];
      if (emaNow.isNaN || emaLag.isNaN) {
        trendOkBull = false;
        trendOkBear = false;
      } else {
        final slope = emaNow - emaLag;
        final minSlope = minTrendSlopeAtr * 0.55 * atrNow;
        trendOkBull = c.close > emaNow &&
            ema20Now > emaNow &&
            ema20Now > ema20Lag &&
            slope >= minSlope;
        trendOkBear = c.close < emaNow &&
            ema20Now < emaNow &&
            ema20Now < ema20Lag &&
            -slope >= minSlope;
      }
    }

    final bullCandle = c.close > c.open && clv > 0.05;
    final bearCandle = c.close < c.open && clv < -0.05;

    if (bullCross &&
        sNow >= scoreThreshold &&
        kNow > 0 &&
        kNow > kPrev &&
        bullCandle &&
        trendOkBull) {
      final entry = c.close;
      var swingLow = c.low;
      for (var j = math.max(0, i - 5); j < i; j++) {
        if (candles[j].low < swingLow) swingLow = candles[j].low;
      }
      final rawSl = swingLow - (stopAtrBuffer * 0.85) * atrNow;
      final minRisk = minRiskAtr * atrNow;
      final maxRisk = 3.5 * atrNow;
      final risk = math.min(maxRisk, math.max(entry - rawSl, minRisk));
      final sl = entry - risk;
      signals.add(KaeSignal(
        index: i,
        direction: 1,
        score: sNow,
        trigger: tNow,
        kinetic: kNow,
        absorption: aNow,
        compressionRatio: crNow,
        entry: entry,
        stopLoss: sl,
        tp1: entry + tp1Ratio * risk,
        tp2: entry + tp2Ratio * risk,
      ));
      lastSignalBar = i;
    } else if (bearCross &&
        sNow <= -scoreThreshold &&
        kNow < 0 &&
        kNow < kPrev &&
        bearCandle &&
        trendOkBear) {
      final entry = c.close;
      var swingHigh = c.high;
      for (var j = math.max(0, i - 5); j < i; j++) {
        if (candles[j].high > swingHigh) swingHigh = candles[j].high;
      }
      final rawSl = swingHigh + (stopAtrBuffer * 0.85) * atrNow;
      final minRisk = minRiskAtr * atrNow;
      final maxRisk = 3.5 * atrNow;
      final risk = math.min(maxRisk, math.max(rawSl - entry, minRisk));
      final sl = entry + risk;
      signals.add(KaeSignal(
        index: i,
        direction: -1,
        score: sNow,
        trigger: tNow,
        kinetic: kNow,
        absorption: aNow,
        compressionRatio: crNow,
        entry: entry,
        stopLoss: sl,
        tp1: entry - tp1Ratio * risk,
        tp2: entry - tp2Ratio * risk,
      ));
      lastSignalBar = i;
    }
  }

  return KaeSeries(
    score: score,
    trigger: trigger,
    kinetic: kineticEma,
    absorption: absorption,
    compressionRatio: compRatio,
    signals: signals,
  );
}

/// Converts KAE signals to [ChartMark]s for optional chart rendering.
List<ChartMark> kaeMarks(List<Candle> candles, {int scanBars = 240}) {
  final series = computeKae(candles);
  if (series.signals.isEmpty) return const [];
  final cutoff = math.max(0, candles.length - scanBars);
  return [
    for (final s in series.signals)
      if (s.index >= cutoff)
        ChartMark(candles[s.index].ts, s.direction, s.isBuy ? 'KAE+' : 'KAE-'),
  ];
}
