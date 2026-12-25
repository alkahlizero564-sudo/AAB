import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class WeResult {
  /// درجة زخم وتوافق WE ضمن المجال [-100, 100] على كل شمعة.
  final List<double> score;

  /// خط الاتجاه المتحرك التكيفي؛ يصعد مع الصعود ويهبط مع الهبوط بسلاسة.
  final List<double> line;

  /// خط وقف متحرك مساند (غير معروض حالياً على الشارت) يتحرك باتجاه الصفقة فقط.
  final List<double> trail;

  /// حالة الاتجاه الصاعد/الهابط المتزامنة 100% مع انعكاسات الخط والإشارات.
  final List<bool> bullish;

  /// إشارات دخول مؤكدة ومتناوبة عند تغيّر لون الخط: +1 شراء، -1 بيع، 0 بدون إشارة.
  final List<int> signals;

  const WeResult({
    required this.score,
    required this.line,
    required this.trail,
    required this.bullish,
    required this.signals,
  });
}

/// يحسب مؤشر WE كخط متحرك انسيابي يتبع الاتجاه (صاعد مع الصعود وهابط مع الهبوط).
///
/// يجمع بين:
/// 1) خط موجة تكيفي (Impulse-Boosted Zero-Lag DEMA + SuperSmoother 6.5) يتحرك بسلاسة مع السعر ويخمّد ضوضاء الذيول.
/// 2) درجة زخم وتوافق صافية (`score`) من ميل الخط وتموضع السعر وتوافق EPRO وFR وHH.
/// 3) آلة حالة موحدة متناوبة تضمن تطابق لون الخط مع اتجاهه الحقيقي وتمنع الوميض الكاذب في التذبذب الضيق.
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

  // تنقية الأسعار وقياس اقتناع جسم الشمعة لتخميد الذيول الكاذبة وتفادي NaN/Infinity.
  final safeClose = List<double>.filled(n, 0.0);
  final src = List<double>.filled(n, 0.0);
  final bodyRatio = List<double>.filled(n, 0.5);
  var lastClose = candles.first.close.isFinite ? candles.first.close : 0.0;
  var lastSrc = lastClose;
  for (var i = 0; i < n; i++) {
    final c = candles[i];
    if (c.close.isFinite) {
      lastClose = c.close;
      if (c.high.isFinite && c.low.isFinite) {
        lastSrc = (2.0 * c.close + c.high + c.low) * 0.25;
        final range = (c.high - c.low).abs();
        bodyRatio[i] = range > 1e-12 && c.open.isFinite
            ? ((c.close - c.open).abs() / range).clamp(0.0, 1.0).toDouble()
            : 0.5;
      } else {
        lastSrc = c.close;
      }
    }
    safeClose[i] = lastClose;
    src[i] = lastSrc;
  }

  // كفاءة الحركة المحلية (10 شمعات) مدمجة مع كفاءة EPRO لتسريع الخط في الاتجاه وتهدئته في العرضي.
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

  // نواة خط متحرك تكيفي (Impulse-Boosted Zero-Lag DEMA) تتبع السعر صعوداً وهبوطاً.
  final zl = List<double>.filled(n, src[0]);
  var ema1 = src[0];
  var ema2 = src[0];
  for (var i = 1; i < n; i++) {
    final er = erSeries[i];
    final rawAtr = atrV[i];
    final fallbackRange = (candles[i].high.isFinite && candles[i].low.isFinite)
        ? (candles[i].high - candles[i].low).abs()
        : 0.0;
    final a = (rawAtr.isFinite && rawAtr > 0)
        ? rawAtr
        : (fallbackRange > 0
              ? fallbackRange
              : math.max(safeClose[i].abs() * 1e-4, 1e-6));

    final stepImpulse = ((src[i] - src[i - 1]).abs() / a)
        .clamp(0.0, 2.0)
        .toDouble();
    final impulseBoost = stepImpulse > 0.65 ? (stepImpulse - 0.65) * 0.22 : 0.0;
    final wickDamp = er < 0.28 && bodyRatio[i] < 0.35 ? 0.72 : 1.0;

    final alpha = ((0.08 + 0.28 * math.pow(er, 1.15) + impulseBoost) * wickDamp)
        .clamp(0.06, 0.58)
        .toDouble();
    ema1 = alpha * src[i] + (1.0 - alpha) * ema1;
    ema2 = alpha * ema1 + (1.0 - alpha) * ema2;
    final gain = 1.0 + 0.15 * (impulseBoost > 0 ? 1.0 : er);
    zl[i] = (1.0 + gain) * ema1 - gain * ema2;
  }

  // مرشح SuperSmoother ثنائي القطب لتنعيم حركة الخط دون تأخير ملحوظ.
  const ssPeriod = 6.5;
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
  const minSignalGap = 3;

  var prevScore = double.nan;
  var state = 0; // 1 = صاعد، -1 = هابط
  var lastSignalIndex = -999;
  var peakLine = -double.maxFinite;
  var troughLine = double.maxFinite;
  var activeTrail = double.nan;

  for (var i = warmup; i < n; i++) {
    final curLine = wave[i];
    final prevLine = wave[i - 1];
    final close = safeClose[i];
    final rawAtr = atrV[i];
    final fallbackRange = (candles[i].high.isFinite && candles[i].low.isFinite)
        ? (candles[i].high - candles[i].low).abs()
        : 0.0;
    final a = (rawAtr.isFinite && rawAtr > 0)
        ? rawAtr
        : (fallbackRange > 0
              ? fallbackRange
              : math.max(curLine.abs() * 1e-4, 1e-6));
    final er = erSeries[i];

    // 1) درجة الزخم والتوافق (ميل الخط + تموضع السعر + EPRO/FR/HH) ضمن [-100, 100].
    final slope2 = _weTanh((curLine - wave[i - 2]) / (0.85 * a));
    final slope5 = _weTanh((curLine - wave[i - 5]) / (1.7 * a));
    final slope9 = _weTanh((curLine - wave[i - 9]) / (2.6 * a));
    final waveSlope = 0.50 * slope2 + 0.30 * slope5 + 0.20 * slope9;
    final priceBias = _weTanh((close - curLine) / (1.05 * a));

    var consSum = 0.0;
    var consCount = 0;
    for (final series in [eproResult.average, frResult.average, hh]) {
      if (series[i].isFinite && i >= 38 && series[i - 5].isFinite) {
        final d3 = _weTanh((series[i] - series[i - 3]) / (1.1 * a));
        final d5 = _weTanh((series[i] - series[i - 5]) / (1.8 * a));
        consSum += 0.55 * d3 + 0.45 * d5;
        consCount++;
      } else if (series[i].isFinite && series[i - 3].isFinite) {
        consSum += _weTanh((series[i] - series[i - 3]) / (1.1 * a));
        consCount++;
      }
    }
    final consensus = consCount > 0 ? consSum / consCount : waveSlope;
    final rawScore =
        100.0 *
        (0.50 * waveSlope + 0.25 * priceBias + 0.25 * consensus) *
        (0.35 + 0.65 * er);
    final smoothedScore = prevScore.isFinite
        ? 0.52 * rawScore + 0.48 * prevScore
        : rawScore;
    prevScore = smoothedScore.clamp(-100.0, 100.0).toDouble();
    score[i] = prevScore;

    // 2) تلوين الخط حسب اتجاهه الفعلي مع هامش ATR متكيف يمنع الوميض في التذبذب الضيق.
    final lineRising = curLine > prevLine;
    final lineFalling = curLine < prevLine;
    final band = (0.12 + 0.30 * math.pow(1.0 - er, 1.3)) * a;
    final trailDist = (0.90 + 0.60 * (1.0 - er)) * a;

    if (state == 0) {
      state = curLine >= prevLine ? 1 : -1;
      peakLine = curLine;
      troughLine = curLine;
      activeTrail = state == 1 ? curLine - trailDist : curLine + trailDist;
    } else if (state == 1) {
      if (curLine > peakLine) peakLine = curLine;
      final candidateTrail = curLine - trailDist;
      if (candidateTrail > activeTrail) activeTrail = candidateTrail;

      final drop = peakLine - curLine;
      final canFlip = (i - lastSignalIndex) >= minSignalGap;
      if (canFlip && lineFalling && drop >= band && close <= curLine + 0.10 * a) {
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
      if (canFlip && lineRising && rise >= band && close >= curLine - 0.10 * a) {
        state = 1;
        signals[i] = 1;
        lastSignalIndex = i;
        peakLine = curLine;
        activeTrail = curLine - trailDist;
      }
    }

    line[i] = curLine;
    trail[i] = activeTrail;
    bullish[i] = state == 1;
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
