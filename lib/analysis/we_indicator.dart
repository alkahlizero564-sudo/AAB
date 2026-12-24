import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class WeResult {
  /// درجة زخم وتوافق WE ضمن المجال [-100, 100] على كل شمعة.
  final List<double> score;

  /// خط الموجة التكيفي عديم التأخر (Impulse-Accelerated Zero-Lag Wave).
  final List<double> line;

  /// خط الوقف/الدعم والمقاومة المتحرك المتكيف (يرتفع فقط في الصعود ويهبط فقط في الهبوط).
  final List<double> trail;

  /// حالة الاتجاه الصاعد/الهابط للخط متزامنة 100% مع إشارات الدخول المؤكدة.
  final List<bool> bullish;

  /// إشارات دخول مؤكدة ومتناوبة عند كل انعكاس للون: +1 شراء، -1 بيع، 0 بدون إشارة.
  final List<int> signals;

  const WeResult({
    required this.score,
    required this.line,
    required this.trail,
    required this.bullish,
    required this.signals,
  });
}

/// يحسب مؤشر WE المطور (Impulse-Accelerated Zero-Lag Consensus Wave).
///
/// يجمع بين:
/// 1) موجة Zero-Lag تكيفية مسرّعة بالاندفاع السعري ومخمّدة لضوضاء الذيول في التذبذب.
/// 2) درجة زخم وتوافق متعددة المصادر (EPRO + FR + HH + ميل الموجة + تموضع السعر).
/// 3) آلة حالة موحدة تضمن تطابق لون الخط وإشارات الدخول 100% بدون وميض.
/// 4) قناة دعم/مقاومة متحركة (trail) تتبع الاتجاه وتمنع التراجع أثناء الموجة.
WeResult buildWe(List<Candle> candles) {
  final n = candles.length;
  final score = List<double>.filled(n, double.nan);
  final line = List<double>.filled(n, double.nan);
  final trail = List<double>.filled(n, double.nan);
  final bullish = List<bool>.filled(n, true);
  final signals = List<int>.filled(n, 0);
  if (n < 40) {
    return WeResult(
      score: score,
      line: line,
      trail: trail,
      bullish: bullish,
      signals: signals,
    );
  }

  final eproResult = buildEpro(candles, includeLastCandle: true);
  final frResult = buildFr(candles, includeLastCandle: true);
  final hh = hhSeries(candles);
  final atrV = atr(candles, 14);

  // سعر موزون + قياس اقتناع جسم الشمعة لتخميد الذيول الكاذبة في التذبذب.
  final src = List<double>.filled(n, 0.0);
  final bodyRatio = List<double>.filled(n, 0.5);
  var lastValid = candles.first.close.isFinite ? candles.first.close : 0.0;
  for (var i = 0; i < n; i++) {
    final c = candles[i];
    if (c.close.isFinite && c.high.isFinite && c.low.isFinite) {
      lastValid = (2.0 * c.close + c.high + c.low) * 0.25;
      final range = (c.high - c.low).abs();
      bodyRatio[i] = range > 1e-12 && c.open.isFinite
          ? ((c.close - c.open).abs() / range).clamp(0.0, 1.0).toDouble()
          : 0.5;
    } else if (c.close.isFinite) {
      lastValid = c.close;
    }
    src[i] = lastValid;
  }

  // كفاءة الحركة المحلية (10 شمعات) مدمجة مع كفاءة EPRO.
  const erPeriod = 10;
  final erSeries = List<double>.filled(n, 0.5);
  for (var i = erPeriod; i < n; i++) {
    final net = (src[i] - src[i - erPeriod]).abs();
    var path = 0.0;
    for (var j = i - erPeriod + 1; j <= i; j++) {
      path += (src[j] - src[j - 1]).abs();
    }
    final localEr = path > 0 ? (net / path).clamp(0.0, 1.0).toDouble() : 0.0;
    final eproEr = eproResult.efficiencyRatio[i];
    erSeries[i] = eproEr.isFinite
        ? (0.60 * localEr + 0.40 * eproEr.clamp(0.0, 1.0)).toDouble()
        : localEr;
  }

  // نواة Zero-Lag التكيفية المسرّعة بالاندفاع (Impulse-Boosted DEMA).
  final zl = List<double>.filled(n, src[0]);
  var ema1 = src[0];
  var ema2 = src[0];
  for (var i = 1; i < n; i++) {
    final er = erSeries[i];
    final rawAtr = atrV[i];
    final a = (rawAtr.isFinite && rawAtr > 0)
        ? rawAtr
        : math.max((candles[i].high - candles[i].low).abs(), 1e-6);

    // قياس الاندفاع اللحظي نسبةً لـ ATR لتسريع الاستجابة عند الانفجارات السعرية الحقيقية.
    final stepImpulse = ((src[i] - src[i - 1]).abs() / a).clamp(0.0, 2.0).toDouble();
    final impulseBoost = stepImpulse > 0.65 ? (stepImpulse - 0.65) * 0.22 : 0.0;
    final wickDamp = er < 0.28 && bodyRatio[i] < 0.35 ? 0.72 : 1.0;

    final alpha = ((0.11 + 0.36 * math.pow(er, 1.15) + impulseBoost) * wickDamp)
        .clamp(0.08, 0.58)
        .toDouble();
    ema1 = alpha * src[i] + (1.0 - alpha) * ema1;
    ema2 = alpha * ema1 + (1.0 - alpha) * ema2;
    final gain = 1.0 + 0.20 * (impulseBoost > 0 ? 1.0 : er);
    zl[i] = (1.0 + gain) * ema1 - gain * ema2;
  }

  // مرشح SuperSmoother ثنائي القطب خفيف لتنعيم الموجة دون تأخير.
  const ssPeriod = 4.5;
  final a1 = math.exp(-1.41421356 * math.pi / ssPeriod);
  final b1 = 2.0 * a1 * math.cos(1.41421356 * math.pi / ssPeriod);
  final c2Coef = b1;
  final c3Coef = -(a1 * a1);
  final c1Coef = 1.0 - c2Coef - c3Coef;

  final wave = List<double>.from(zl);
  for (var i = 2; i < n; i++) {
    wave[i] =
        c1Coef * 0.5 * (zl[i] + zl[i - 1]) +
        c2Coef * wave[i - 1] +
        c3Coef * wave[i - 2];
  }

  const warmup = 20;
  const minSignalGap = 8;
  var prevScore = double.nan;
  var state = 0; // 1 = صاعد، -1 = هابط
  var lastSignalIndex = -999;
  var peakLine = -double.maxFinite;
  var troughLine = double.maxFinite;
  var activeTrail = double.nan;

  for (var i = warmup; i < n; i++) {
    final curLine = wave[i];
    final prevLine = wave[i - 1];
    line[i] = curLine;

    final rawAtr = atrV[i];
    final fallbackRange = (candles[i].high - candles[i].low).abs();
    final a = (rawAtr.isFinite && rawAtr > 0)
        ? rawAtr
        : (fallbackRange > 0 ? fallbackRange : math.max(curLine.abs() * 1e-4, 1e-6));
    final er = erSeries[i];

    // 1) ميل الموجة متعدد الآفاق (2، 5، 9 شمعات)
    final slope2 = _weTanh((curLine - wave[i - 2]) / (0.85 * a));
    final slope5 = _weTanh((curLine - wave[i - 5]) / (1.7 * a));
    final slope9 = _weTanh((curLine - wave[i - 9]) / (2.6 * a));
    final waveSlope = 0.52 * slope2 + 0.30 * slope5 + 0.18 * slope9;

    // 2) تموضع السعر بالنسبة للموجة + اقتناع جسم الشمعة
    final priceBias = _weTanh((candles[i].close - curLine) / (1.05 * a));

    // 3) توافق المحركات المساندة (EPRO + FR + HH)
    var consensusSum = 0.0;
    var consensusCount = 0;
    for (final series in [eproResult.average, frResult.average, hh]) {
      if (series[i].isFinite && series[i - 3].isFinite) {
        consensusSum += _weTanh((series[i] - series[i - 3]) / (1.1 * a));
        consensusCount++;
      }
    }
    final consensus = consensusCount > 0 ? consensusSum / consensusCount : waveSlope;

    final rawScore =
        100.0 *
        (0.48 * waveSlope + 0.28 * priceBias + 0.24 * consensus) *
        (0.32 + 0.68 * er);
    final smoothedScore = prevScore.isFinite
        ? 0.58 * rawScore + 0.42 * prevScore
        : rawScore;
    prevScore = smoothedScore.clamp(-100.0, 100.0).toDouble();
    score[i] = prevScore;

    // 4) آلة الحالة الموحدة + فلتر الاتجاه الكلي لمقاومة التذبذب العرضي
    final lineRising = curLine > prevLine;
    final lineFalling = curLine < prevLine;
    final close = candles[i].close;
    final open = candles[i].open;
    final macroUp = i >= 36 ? curLine >= wave[i - 16] : lineRising;
    final baseBand = (0.085 + 0.28 * math.pow(1.0 - er, 1.4)) * a;
    final buyBand = macroUp ? baseBand * 0.90 : baseBand * 1.32;
    final sellBand = !macroUp ? baseBand * 0.90 : baseBand * 1.32;
    final trailDist = (0.55 + 0.45 * (1.0 - er)) * a;

    if (state == 0) {
      state = (curLine >= prevLine && prevScore >= 0) ? 1 : -1;
      peakLine = curLine;
      troughLine = curLine;
      activeTrail = state == 1 ? curLine - trailDist : curLine + trailDist;
    } else if (state == 1) {
      if (curLine > peakLine) peakLine = curLine;
      final candidateTrail = curLine - trailDist;
      if (candidateTrail > activeTrail) activeTrail = candidateTrail;

      final drop = peakLine - curLine;
      final canFlip = (i - lastSignalIndex) >= minSignalGap;
      final candleBearish = !open.isFinite || close <= open || drop >= 1.5 * sellBand;
      final momentumOk = prevScore <= -5.0 || drop >= 1.8 * sellBand;
      final closeConfirm = er >= 0.35 ? close <= curLine + 0.08 * a : close < curLine;
      if (canFlip &&
          lineFalling &&
          drop >= sellBand &&
          closeConfirm &&
          candleBearish &&
          momentumOk) {
        state = -1;
        signals[i] = -1;
        lastSignalIndex = i;
        troughLine = curLine;
        activeTrail = curLine + trailDist;
      }
    } else {
      if (curLine < troughLine) troughLine = curLine;
      final candidateTrail = curLine + trailDist;
      if (candidateTrail < activeTrail) activeTrail = candidateTrail;

      final rise = curLine - troughLine;
      final canFlip = (i - lastSignalIndex) >= minSignalGap;
      final candleBullish = !open.isFinite || close >= open || rise >= 1.5 * buyBand;
      final momentumOk = prevScore >= 5.0 || rise >= 1.8 * buyBand;
      final closeConfirm = er >= 0.35 ? close >= curLine - 0.08 * a : close > curLine;
      if (canFlip &&
          lineRising &&
          rise >= buyBand &&
          closeConfirm &&
          candleBullish &&
          momentumOk) {
        state = 1;
        signals[i] = 1;
        lastSignalIndex = i;
        peakLine = curLine;
        activeTrail = curLine - trailDist;
      }
    }

    bullish[i] = state == 1;
    trail[i] = activeTrail;
  }

  final firstBull = bullish[warmup];
  for (var i = 0; i < warmup; i++) {
    bullish[i] = firstBull;
  }

  return WeResult(
    score: score,
    line: line,
    trail: trail,
    bullish: bullish,
    signals: signals,
  );
}

double _weTanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
