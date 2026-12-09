import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

/// صفقة GF المؤكدة بعد إغلاق شمعة الكسر.
/// [i] هو موضع شمعة الإشارة، و[entryIndex] افتتاح الشمعة التالية.
class GfSignal {
  final int i;
  final int entryIndex;
  final int dir; // +1 شراء، -1 بيع
  final double entry;
  final double stop;
  final double target1;
  final double target2;
  final double target3;
  final int score; // توافق EPRO + HH + FR (ثلاثة من ثلاثة)
  final String reason;

  const GfSignal({
    required this.i,
    required this.entryIndex,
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

/// إعدادات ثابتة قابلة لإعادة الإنتاج؛ تجنبنا كشف مقابض كثيرة لضبط النتيجة.
class GfConfig {
  final double minEfficiency;
  final int eproSlopeBars;
  final int hhSlopeBars;
  final int atrPeriod;
  final int pivotLeft;
  final int pivotRight;
  final double breakoutAtrBuffer;
  final double minBodyAtr;
  final double stopAtr;
  final double stopBufferAtr;
  final double maxRiskAtr;
  final double maxGapAtr;
  final int cooldownBars;
  final int volumePeriod;

  const GfConfig({
    this.minEfficiency = 0.15,
    this.eproSlopeBars = 5,
    this.hhSlopeBars = 2,
    this.atrPeriod = 14,
    this.pivotLeft = 3,
    this.pivotRight = 3,
    this.breakoutAtrBuffer = 0.10,
    this.minBodyAtr = 0.20,
    this.stopAtr = 1.50,
    this.stopBufferAtr = 0.20,
    this.maxRiskAtr = 3.00,
    this.maxGapAtr = 0.50,
    this.cooldownBars = 12,
    this.volumePeriod = 20,
  });
}

/// يبني GF من الحسابات الفعلية للمشروع، دون بدائل تقريبية أو شموع مستقبلية.
///
/// القرار عند إغلاق i، والتنفيذ الافتراضي عند افتتاح i+1. لذلك لا تصدر
/// إشارة للشمعة الأخيرة إذ لا توجد شمعة تالية لتنفيذها. الهيكل هو آخر Pivot
/// مؤكد بعد [pivotRight] شموع؛ يلزم إغلاق عابر للمستوى مع هامش ATR، واتجاه
/// EPRO/HH/FR الثلاثة، واندفاع شمعة وحجم أعلى من متوسط العشرين السابقة.
GfResult buildGf(List<Candle> candles, {GfConfig config = const GfConfig()}) {
  final n = candles.length;
  if (n == 0) {
    return const GfResult(
      epro: [],
      hh: [],
      fr: [],
      eproTrend: [],
      hhTrend: [],
      frTrend: [],
      structure: [],
      lastSwingHigh: [],
      lastSwingLow: [],
      signals: [],
    );
  }

  // دوال التطبيق نفسها؛ EPRO وFR يستبعدان الذيل الحي افتراضياً.
  final eproResult = buildEpro(candles);
  final frResult = buildFr(candles);
  final epro = eproResult.average;
  final fr = frResult.average;
  final hh = hhSeries(candles);
  final at = atr(candles, config.atrPeriod);
  final eproTrend = List<int>.filled(n, 0);
  final hhTrend = List<int>.filled(n, 0);
  final frTrend = List<int>.filled(n, 0);
  final structure = List<int>.filled(n, 0);
  final lastHigh = List<double>.filled(n, double.nan);
  final lastLow = List<double>.filled(n, double.nan);
  final volumeSma = List<double>.filled(n, double.nan);
  final signals = <GfSignal>[];

  // متوسط الحجم السابق فقط (لا يضم حجم شمعة الإشارة نفسها).
  var volumeSum = 0.0;
  for (var i = 0; i < n; i++) {
    if (i > 0) volumeSum += candles[i - 1].volume;
    if (i > config.volumePeriod) {
      volumeSum -= candles[i - config.volumePeriod - 1].volume;
    }
    if (i >= config.volumePeriod) {
      volumeSma[i] = volumeSum / config.volumePeriod;
    }
  }

  var swingHigh = double.nan;
  var swingLow = double.nan;
  var previousSwingHigh = double.nan;
  var previousSwingLow = double.nan;
  var lastStructure = 0;
  var lastSignal = -config.cooldownBars - 1;

  // candles.last قد تكون حية؛ لا نستخدمها كشمعة إشارة، لكنها افتتاح i+1
  // عند صدور إشارة الشمعة المغلقة السابقة.
  for (var i = 0; i < n - 1; i++) {
    if (i >= config.eproSlopeBars &&
        epro[i].isFinite &&
        epro[i - config.eproSlopeBars].isFinite &&
        eproResult.efficiencyRatio[i].isFinite &&
        eproResult.efficiencyRatio[i] >= config.minEfficiency) {
      final slope = epro[i] - epro[i - config.eproSlopeBars];
      eproTrend[i] = slope > 0 ? 1 : (slope < 0 ? -1 : 0);
    }
    if (i >= config.hhSlopeBars &&
        hh[i].isFinite &&
        hh[i - config.hhSlopeBars].isFinite) {
      final slope = hh[i] - hh[i - config.hhSlopeBars];
      hhTrend[i] = slope > 0 ? 1 : (slope < 0 ? -1 : 0);
    }
    if (i >= 1 && fr[i].isFinite && fr[i - 1].isFinite) {
      final slope = fr[i] - fr[i - 1];
      frTrend[i] = slope > 0 ? 1 : (slope < 0 ? -1 : 0);
    }

    // Pivot عند p لا يصبح متاحاً إلا بعد إغلاق pivotRight شموع لاحقة.
    final p = i - config.pivotRight;
    if (p >= config.pivotLeft) {
      var isHigh = true;
      var isLow = true;
      for (var j = p - config.pivotLeft; j <= p + config.pivotRight; j++) {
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

    if (i < 1 ||
        i - lastSignal < config.cooldownBars ||
        !at[i].isFinite ||
        at[i] <= 0 ||
        !volumeSma[i].isFinite ||
        !swingHigh.isFinite ||
        !swingLow.isFinite) {
      continue;
    }

    final candle = candles[i];
    final bodyAtr = (candle.close - candle.open).abs() / at[i];
    final volumeOk = candle.volume >= volumeSma[i];
    final impulseOk = bodyAtr >= config.minBodyAtr && volumeOk;
    final priorClose = candles[i - 1].close;
    final buyScore = (eproTrend[i] == 1 ? 1 : 0) +
        (hhTrend[i] == 1 ? 1 : 0) +
        (frTrend[i] == 1 ? 1 : 0);
    final sellScore = (eproTrend[i] == -1 ? 1 : 0) +
        (hhTrend[i] == -1 ? 1 : 0) +
        (frTrend[i] == -1 ? 1 : 0);

    final longBreak = priorClose <= swingHigh &&
        candle.close > swingHigh + at[i] * config.breakoutAtrBuffer;
    final shortBreak = priorClose >= swingLow &&
        candle.close < swingLow - at[i] * config.breakoutAtrBuffer;

    int? direction;
    if (buyScore == 3 && longBreak && candle.close > candle.open && impulseOk) {
      direction = 1;
    } else if (sellScore == 3 &&
        shortBreak &&
        candle.close < candle.open &&
        impulseOk) {
      direction = -1;
    }
    if (direction == null) continue;

    // سعر الافتتاح التالي متاح في لحظة بدء شمعة التنفيذ، وليس إغلاق إشارة سابقاً.
    final entry = candles[i + 1].open;
    if (!entry.isFinite || entry <= 0) continue;
    final gapAtr = (entry - candle.close).abs() / at[i];
    if (gapAtr > config.maxGapAtr) continue;

    final stop = direction > 0
        ? math.min(swingLow, entry - at[i] * config.stopAtr) -
            at[i] * config.stopBufferAtr
        : math.max(swingHigh, entry + at[i] * config.stopAtr) +
            at[i] * config.stopBufferAtr;
    final risk = direction > 0 ? entry - stop : stop - entry;
    if (!risk.isFinite || risk <= 0 || risk > at[i] * config.maxRiskAtr) {
      continue;
    }

    final sign = direction.toDouble();
    signals.add(
      GfSignal(
        i: i,
        entryIndex: i + 1,
        dir: direction,
        entry: entry,
        stop: stop,
        target1: entry + sign * risk,
        target2: entry + sign * risk * 2,
        target3: entry + sign * risk * 3,
        score: 3,
        reason: direction > 0
            ? 'EPRO + HH + FR + كسر قمة مؤكدة'
            : 'EPRO + HH + FR + كسر قاع مؤكد',
      ),
    );
    lastSignal = i;
  }

  return GfResult(
    epro: epro,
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
