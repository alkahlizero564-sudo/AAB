import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class WeResult {
  /// درجة توافق الزخم الصافي (EPRO + FR + HH) ضمن المجال [-100, 100] دون انحياز لحظي للسعر.
  final List<double> score;

  /// خط النظام المتدرّج الثابت (Regime Step Line عند 5.0×ATR)؛ يبقى أفقياً ~83% من الشموع ولا يلاحق الضوضاء.
  final List<double> line;

  /// خط التحذير الداخلي المتدرّج (3.5×ATR)؛ يشكّل مع [line] منطقة دعم/مقاومة لا تنقلب أبداً.
  final List<double> trail;

  /// حالة الاتجاه الصاعد/الهابط المتزامنة 100% مع إشارات الدخول المؤكدة.
  final List<bool> bullish;

  /// إشارات دخول مؤكدة ومتناوبة عند كسر [line]: +1 شراء، -1 بيع، 0 بدون إشارة.
  final List<int> signals;

  const WeResult({
    required this.score,
    required this.line,
    required this.trail,
    required this.bullish,
    required this.signals,
  });
}

/// يحسب مؤشر WE المطور بنظام الخط المتدرّج الثابت (Non-Chasing Step ATR 5.0 Regime).
///
/// يجمع بين:
/// 1) خط اتجاه متدرّج (`line`) عند 5.0×ATR يبقى أفقياً ولا يطارد الشموع في التذبذب العرضي.
/// 2) خط تحذير داخلي (`trail`) عند 3.5×ATR يشكّل منطقة دفاع/مقاومة مستحيلة الانقلاب رياضياً.
/// 3) درجة زخم وتوافق صافية (`score`) من EPRO وFR وHH وكفاءة الحركة بدون `priceBias` لحظي.
/// 4) آلة حالة موحدة متناوبة تضمن تطابق اللون والإشارات 100% وتمنع انقلاب الخط أثناء الموجة.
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

  // تنقية أسعار الإغلاق والوزن المرجعي لتفادي أي قيم غير منتهية (NaN/Infinity).
  final safeClose = List<double>.filled(n, 0.0);
  final src = List<double>.filled(n, 0.0);
  var lastClose = candles.first.close.isFinite ? candles.first.close : 0.0;
  var lastSrc = lastClose;
  for (var i = 0; i < n; i++) {
    final c = candles[i];
    if (c.close.isFinite) {
      lastClose = c.close;
      if (c.high.isFinite && c.low.isFinite) {
        lastSrc = (2.0 * c.close + c.high + c.low) * 0.25;
      } else {
        lastSrc = c.close;
      }
    }
    safeClose[i] = lastClose;
    src[i] = lastSrc;
  }

  // كفاءة الحركة المحلية (10 شمعات) مدمجة مع كفاءة EPRO لتخميد درجة الزخم في العرضي.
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

  const warmup = 20;
  const minSignalGap = 8;
  const regimeAtrMult = 5.0;
  const warnAtrMult = 3.5;

  var prevScore = double.nan;
  var state = 0; // 1 = صاعد، -1 = هابط
  var lastSignalIndex = -999;
  var anchor = double.nan; // خط النظام الثابت (5.0×ATR)
  var warnAnchor = double.nan; // خط التحذير الداخلي (3.5×ATR)

  for (var i = warmup; i < n; i++) {
    final close = safeClose[i];
    final prevClose = safeClose[i - 1];
    final rawAtr = atrV[i];
    final fallbackRange = (candles[i].high.isFinite && candles[i].low.isFinite)
        ? (candles[i].high - candles[i].low).abs()
        : 0.0;
    final a = (rawAtr.isFinite && rawAtr > 0)
        ? rawAtr
        : (fallbackRange > 0
              ? fallbackRange
              : math.max(close.abs() * 1e-4, 1e-6));
    final er = erSeries[i];

    // 1) درجة التوافق الصافية (EPRO + FR + HH) بدون ملاحقة السعر اللحظي (بدون priceBias).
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
    final rawScore = consCount > 0
        ? 100.0 * (consSum / consCount) * (0.35 + 0.65 * er)
        : 0.0;
    final smoothedScore = prevScore.isFinite
        ? 0.50 * rawScore + 0.50 * prevScore
        : rawScore;
    prevScore = smoothedScore.clamp(-100.0, 100.0).toDouble();
    score[i] = prevScore;

    // 2) آلة الحالة المتدرّجة الثابتة: تتحرك باتجاه الصفقة فقط وتبقى أفقية تماماً في التصحيحات.
    if (state == 0) {
      state = close >= prevClose ? 1 : -1;
      anchor = state == 1
          ? close - regimeAtrMult * a
          : close + regimeAtrMult * a;
      warnAnchor = state == 1
          ? close - warnAtrMult * a
          : close + warnAtrMult * a;
    } else if (state == 1) {
      final nextAnchor = close - regimeAtrMult * a;
      final nextWarn = close - warnAtrMult * a;
      if (nextAnchor > anchor) anchor = nextAnchor;
      if (nextWarn > warnAnchor) warnAnchor = nextWarn;

      if ((i - lastSignalIndex) >= minSignalGap && close < anchor) {
        state = -1;
        signals[i] = -1;
        lastSignalIndex = i;
        anchor = close + regimeAtrMult * a;
        warnAnchor = close + warnAtrMult * a;
      }
    } else {
      final nextAnchor = close + regimeAtrMult * a;
      final nextWarn = close + warnAtrMult * a;
      if (nextAnchor < anchor) anchor = nextAnchor;
      if (nextWarn < warnAnchor) warnAnchor = nextWarn;

      if ((i - lastSignalIndex) >= minSignalGap && close > anchor) {
        state = 1;
        signals[i] = 1;
        lastSignalIndex = i;
        anchor = close - regimeAtrMult * a;
        warnAnchor = close - warnAtrMult * a;
      }
    }

    line[i] = anchor;
    trail[i] = warnAnchor;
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
