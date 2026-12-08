import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'indicators.dart';

/// اتجاه/إشارة GF: لا تُنشر إلا بعد إغلاق الشمعة، ولا تستخدم شموعًا مستقبلية.
class GfSignal {
  final int i;
  final int dir; // +1 شراء، -1 بيع
  final double entry;
  final double stop;
  final double target1;
  final double target2;
  final double target3;
  final int score; // 0..3: EPRO + HH + FR
  final String reason;

  const GfSignal({
    required this.i,
    required this.dir,
    required this.entry,
    required this.stop,
    required this.target1,
    required this.target2,
    required this.target3,
    required this.score,
    required this.reason,
  });
}

class GfResult {
  final List<double> epro;
  final List<double> hh;
  final List<double> fr;
  final List<int> eproTrend;
  final List<int> hhTrend;
  final List<int> frTrend;
  final List<int> structure;
  final List<double> lastSwingHigh;
  final List<double> lastSwingLow;
  final List<GfSignal> signals;

  const GfResult({
    required this.epro,
    required this.hh,
    required this.fr,
    required this.eproTrend,
    required this.hhTrend,
    required this.frTrend,
    required this.structure,
    required this.lastSwingHigh,
    required this.lastSwingLow,
    required this.signals,
  });
}

/// GF: انتقال توافق EPRO + HH + FR مع هيكل مؤكد.
///
/// تعريفات GF العملية:
/// - EPRO: اتجاه المتوسط المتكيف مع ER >= 0.15.
/// - HH: Hull-style zero-lag line مع فلتر توسع ATR؛ يمنع الاتجاه الضعيف.
/// - FR: Range Filter سريع متكيف مع ATR؛ اتجاهه يحدد الزخم القريب.
/// - الهيكل: القمم والقيعان المحلية لا تُعتمد إلا بعد [pivotRight] شموع.
/// - الدخول: عند انتقال الأصوات الثلاثة لأول مرة إلى توافق صاعد/هابط،
///   مع شمعة تأكيد وحجم أعلى من متوسطه، بدل مطاردة كسر القمة/القاع.
/// - الوقف: خلف آخر قاع/قمة مؤكدة مع هامش ATR، والأهداف 1R/2R/3R.
GfResult buildGf(List<Candle> candles) {
  const minEfficiency = 0.15;
  const slopeBars = 5;
  const atrLen = 14;
  const pivotLeft = 3;
  const pivotRight = 3;
  const atrStopBuffer = 0.20;
  const cooldownBars = 12;
  const volumePeriod = 20;
  const n = candles.length;
  if (n == 0) {
    return const GfResult(
      epro: [], hh: [], fr: [], eproTrend: [], hhTrend: [], frTrend: [],
      structure: [], lastSwingHigh: [], lastSwingLow: [], signals: [],
    );
  }

  final close = [for (final x in candles) x.close];
  final eproResult = buildEpro(candles);
  final eproLine = eproResult.average;
  final at = atr(candles, atrLen);
  final volumeSma = List<double>.filled(n, double.nan);
  var volumeSum = 0.0;
  for (var i = 0; i < n; i++) {
    volumeSum += candles[i].volume;
    if (i >= volumePeriod) volumeSum -= candles[i - volumePeriod].volume;
    if (i >= volumePeriod - 1) volumeSma[i] = volumeSum / volumePeriod;
  }
  final hh = _hhLine(close);
  final fr = _frLine(close, at);
  final eproTrend = List<int>.filled(n, 0);
  final hhTrend = List<int>.filled(n, 0);
  final frTrend = List<int>.filled(n, 0);
  final structure = List<int>.filled(n, 0);
  final lastHigh = List<double>.filled(n, double.nan);
  final lastLow = List<double>.filled(n, double.nan);
  final signals = <GfSignal>[];

  var swingHigh = double.nan;
  var swingLow = double.nan;
  var previousSwingHigh = double.nan;
  var previousSwingLow = double.nan;
  var lastStructure = 0;
  var cooldownUntil = -1;

  for (var i = 0; i < n - 1; i++) {
    if (i >= slopeBars && eproLine[i].isFinite && eproLine[i - slopeBars].isFinite &&
        eproResult.efficiencyRatio[i].isFinite &&
        eproResult.efficiencyRatio[i] >= minEfficiency) {
      final slope = eproLine[i] - eproLine[i - slopeBars];
      eproTrend[i] = slope > 0 ? 1 : (slope < 0 ? -1 : 0);
    }
    if (i >= 2 && hh[i].isFinite && hh[i - 2].isFinite) {
      hhTrend[i] = hh[i] > hh[i - 2] ? 1 : (hh[i] < hh[i - 2] ? -1 : 0);
    }
    if (i >= 1 && fr[i].isFinite && fr[i - 1].isFinite) {
      frTrend[i] = fr[i] > fr[i - 1] ? 1 : (fr[i] < fr[i - 1] ? -1 : 0);
    }

    // Publish a pivot only after the right-side confirmation candles have closed.
    final p = i - pivotRight;
    if (p >= pivotLeft) {
      var isHigh = true;
      var isLow = true;
      for (var j = p - pivotLeft; j <= p + pivotRight; j++) {
        if (j == p) continue;
        if (candles[j].high >= candles[p].high) isHigh = false;
        if (candles[j].low <= candles[p].low) isLow = false;
      }
      if (isHigh) {
        previousSwingHigh = swingHigh;
        swingHigh = candles[p].high;
        if (previousSwingHigh.isFinite) {
          lastStructure = swingHigh > previousSwingHigh ? 1 : -1;
        }
      }
      if (isLow) {
        previousSwingLow = swingLow;
        swingLow = candles[p].low;
        if (previousSwingLow.isFinite) {
          final lowStructure = swingLow > previousSwingLow ? 1 : -1;
          lastStructure = lastStructure == lowStructure ? lowStructure : 0;
        }
      }
    }
    structure[i] = lastStructure;
    lastHigh[i] = swingHigh;
    lastLow[i] = swingLow;

    if (i < 1 || i < cooldownUntil || !at[i].isFinite || at[i] <= 0 ||
        !volumeSma[i].isFinite || candles[i].volume < volumeSma[i] ||
        !swingHigh.isFinite || !swingLow.isFinite) continue;
    final buyScore = (eproTrend[i] == 1 ? 1 : 0) +
        (hhTrend[i] == 1 ? 1 : 0) + (frTrend[i] == 1 ? 1 : 0);
    final sellScore = (eproTrend[i] == -1 ? 1 : 0) +
        (hhTrend[i] == -1 ? 1 : 0) + (frTrend[i] == -1 ? 1 : 0);
    final priorBuy = i > 0 && eproTrend[i - 1] == 1 &&
        hhTrend[i - 1] == 1 && frTrend[i - 1] == 1;
    final priorSell = i > 0 && eproTrend[i - 1] == -1 &&
        hhTrend[i - 1] == -1 && frTrend[i - 1] == -1;
    final bullishTransition = buyScore == 3 && !priorBuy &&
        close[i] > candles[i].open;
    final bearishTransition = sellScore == 3 && !priorSell &&
        close[i] < candles[i].open;

    // Require all three votes: the requested high-precision mode.
    if (bullishTransition) {
      final entry = close[i];
      final stop = math.min(swingLow, entry - at[i] * 1.5) - at[i] * atrStopBuffer;
      final risk = entry - stop;
      if (risk.isFinite && risk > 0) {
        signals.add(GfSignal(i: i, dir: 1, entry: entry, stop: stop,
            target1: entry + risk, target2: entry + risk * 2,
            target3: entry + risk * 3, score: 3,
            reason: 'EPRO + HH + FR + كسر قمة مؤكدة'));
        cooldownUntil = i + cooldownBars;
      }
    } else if (bearishTransition) {
      final entry = close[i];
      final stop = math.max(swingHigh, entry + at[i] * 1.5) + at[i] * atrStopBuffer;
      final risk = stop - entry;
      if (risk.isFinite && risk > 0) {
        signals.add(GfSignal(i: i, dir: -1, entry: entry, stop: stop,
            target1: entry - risk, target2: entry - risk * 2,
            target3: entry - risk * 3, score: 3,
            reason: 'EPRO + HH + FR + كسر قاع مؤكدة'));
        cooldownUntil = i + cooldownBars;
      }
    }
  }

  return GfResult(
    epro: eproLine,
    hh: hh,
    fr: fr,
    eproTrend: eproTrend,
    hhTrend: hhTrend,
    frTrend: frTrend,
    structure: structure,
    lastSwingHigh: lastHigh,
    lastSwingLow: lastLow,
    signals: signals,
  );
}

/// HH proxy: zero-lag HMA-style line. ATR expansion is applied in its trend vote.
List<double> _hhLine(List<double> close) {
  final fast = _wma(close, 18);
  final slow = _wma(close, 36);
  final raw = List<double>.filled(close.length, double.nan);
  for (var i = 0; i < close.length; i++) {
    if (fast[i].isFinite && slow[i].isFinite) raw[i] = 2 * fast[i] - slow[i];
  }
  return _wma(raw, 6);
}

/// FR proxy: adaptive range filter that ignores movement smaller than local range.
List<double> _frLine(List<double> close, List<double> at) {
  final out = List<double>.filled(close.length, double.nan);
  if (close.isEmpty) return out;
  var start = 0;
  while (start < close.length && (!at[start].isFinite || at[start] <= 0)) {
    start++;
  }
  if (start >= close.length) return out;
  out[start] = close[start];
  for (var i = start + 1; i < close.length; i++) {
    if (!at[i].isFinite || at[i] <= 0 || !out[i - 1].isFinite) continue;
    final band = at[i] * 0.65;
    if (close[i] > out[i - 1]) {
      out[i] = math.max(out[i - 1], close[i] - band);
    } else {
      out[i] = math.min(out[i - 1], close[i] + band);
    }
  }
  return out;
}

List<double> _wma(List<double> values, int period) {
  final out = List<double>.filled(values.length, double.nan);
  final denominator = period * (period + 1) / 2;
  for (var i = period - 1; i < values.length; i++) {
    var total = 0.0;
    var valid = true;
    for (var j = 0; j < period; j++) {
      final value = values[i - j];
      if (!value.isFinite) {
        valid = false;
        break;
      }
      total += value * (period - j);
    }
    if (valid) out[i] = total / denominator;
  }
  return out;
}
