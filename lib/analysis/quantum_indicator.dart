import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// صفقة توضيحية ناتجة عن Quantum Structure.
/// الأسعار مستويات تحليلية وليست ضماناً للتنفيذ الفعلي.
class QuantumTrade {
  final int i;
  final int dir;
  final double entry;
  final double stop;
  final double tp1;
  final double tp2;
  final int score;
  final String setup;
  int exitI = -1;
  String exitReason = '';

  QuantumTrade({
    required this.i,
    required this.dir,
    required this.entry,
    required this.stop,
    required this.tp1,
    required this.tp2,
    required this.score,
    required this.setup,
  });

  double get risk => (entry - stop).abs();
}

/// نتيجة المؤشر: اتجاه مركب + درجة توافق + صفقات الإشارة.
class QuantumResult {
  final List<double> emaFast;
  final List<double> emaSlow;
  final List<int> bias;
  final List<int> score;
  final List<int> sweep;
  final List<int> structure;
  final List<QuantumTrade> trades;

  const QuantumResult(
    this.emaFast,
    this.emaSlow,
    this.bias,
    this.score,
    this.sweep,
    this.structure,
    this.trades,
  );
}

/// Quantum Structure:
/// - اتجاه وميل EMA مع تطبيع ATR.
/// - هيكل سوق من محاور مؤكدة فقط.
/// - سحب سيولة من نطاق سابق ثم استعادة المستوى.
/// - شمعة displacement ذات جسم حقيقي مقارنة بـ ATR.
/// - فلتر حجم نسبي عند توفر الحجم.
/// - توافق إطار أعلى اختياري، من دون قيم غير مؤكدة.
///
/// لا يستخدم الشمعة الأخيرة الحية لتوليد إشارة، ولا يضع علامات في الماضي.
QuantumResult buildQuantum(List<Candle> candles, {List<Candle>? htf}) {
  const fastLen = 21;
  const slowLen = 55;
  const atrLen = 14;
  const rangeLen = 20;
  const pivotLeft = 3;
  const pivotRight = 3;
  const sweepWindow = 3;
  const minScore = 4;
  const target1R = 1.5;
  const target2R = 2.5;

  final n = candles.length;
  if (n == 0) return const QuantumResult([], [], [], [], [], [], []);
  final close = [for (final x in candles) x.close];
  final fast = ema(close, fastLen);
  final slow = ema(close, slowLen);
  final at = atr(candles, atrLen);
  final bias = List<int>.filled(n, 0);
  final scores = List<int>.filled(n, 0);
  final sweeps = List<int>.filled(n, 0);
  final structures = List<int>.filled(n, 0);
  final trades = <QuantumTrade>[];

  final higher = htf;
  final higherClose = higher == null ? <double>[] : [for (final x in higher) x.close];
  final higherFast = higher == null ? <double>[] : ema(higherClose, fastLen);
  final higherSlow = higher == null ? <double>[] : ema(higherClose, slowLen);
  var higherIndex = 0;

  int htfBiasAt(int i) {
    if (higher == null || higher.length < slowLen || i <= 0) return 0;
    // Match each lower-timeframe candle to the latest completed HTF candle
    // at or before it; never use a later HTF candle from the future.
    while (higherIndex + 1 < higher.length &&
        !higher[higherIndex + 1].time.isAfter(candles[i].time)) {
      higherIndex++;
    }
    if (higher[higherIndex].time.isAfter(candles[i].time)) return 0;
    if (higherFast[higherIndex].isNaN || higherSlow[higherIndex].isNaN) return 0;
    return higherFast[higherIndex] > higherSlow[higherIndex] &&
            higher[higherIndex].close > higherSlow[higherIndex]
        ? 1
        : higherFast[higherIndex] < higherSlow[higherIndex] &&
                higher[higherIndex].close < higherSlow[higherIndex]
            ? -1
            : 0;
  }

  double lastHigh = double.nan;
  double lastLow = double.nan;
  int lastHighI = -1;
  int lastLowI = -1;
  var activeDir = 0;
  var lastSweepDir = 0;
  var lastSweepI = -1000000;
  QuantumTrade? active;
  final completedEnd = n - 2;

  for (var i = 1; i <= completedEnd; i++) {
    final a = at[i];
    if (a.isNaN || a <= 0 || fast[i].isNaN || slow[i].isNaN) continue;

    final slope = i >= 5 && !slow[i - 5].isNaN ? slow[i] - slow[i - 5] : 0.0;
    final trend = fast[i] > slow[i] && close[i] > slow[i] && slope > 0
        ? 1
        : fast[i] < slow[i] && close[i] < slow[i] && slope < 0
            ? -1
            : 0;

    final priorHigh = lastHigh;
    final priorLow = lastLow;
    final rangeStart = math.max(0, i - rangeLen);
    var rangeHigh = -double.infinity;
    var rangeLow = double.infinity;
    for (var j = rangeStart; j < i; j++) {
      rangeHigh = math.max(rangeHigh, candles[j].high);
      rangeLow = math.min(rangeLow, candles[j].low);
    }

    final bullishSweep = candles[i].low < rangeLow && close[i] > rangeLow && close[i] > candles[i].open;
    final bearishSweep = candles[i].high > rangeHigh && close[i] < rangeHigh && close[i] < candles[i].open;
    final sweep = bullishSweep ? 1 : bearishSweep ? -1 : 0;
    sweeps[i] = sweep;
    if (sweep != 0) {
      lastSweepDir = sweep;
      lastSweepI = i;
    }

    final body = (close[i] - candles[i].open).abs();
    final displacement = body >= a * 0.65 && body / math.max(candles[i].high - candles[i].low, a * 0.1) >= 0.55;
    final displacementDir = close[i] > candles[i].open ? 1 : close[i] < candles[i].open ? -1 : 0;
    final bosUp = !priorHigh.isNaN && close[i] > priorHigh && close[i - 1] <= priorHigh;
    final bosDown = !priorLow.isNaN && close[i] < priorLow && close[i - 1] >= priorLow;
    final bos = bosUp ? 1 : bosDown ? -1 : 0;
    structures[i] = bos;

    final meanVolume = i >= 20
        ? candles.sublist(i - 20, i).fold<double>(0, (s, x) => s + x.volume) / 20
        : 0.0;
    final volumeReady = meanVolume > 0 && candles[i].volume > 0;
    final volumeDir = volumeReady && candles[i].volume >= meanVolume * 1.15 ? displacementDir : 0;
    final higherDir = htfBiasAt(i);

    var composite = 0;
    if (trend != 0) composite += trend;
    if (sweep != 0) composite += sweep;
    if (bos != 0) composite += bos;
    if (displacementDir != 0 && displacement) composite += displacementDir;
    if (volumeDir != 0) composite += volumeDir;
    if (higherDir != 0) composite += higherDir;
    scores[i] = composite;
    bias[i] = composite > 0 ? 1 : composite < 0 ? -1 : trend;

    // إدارة الصفقة الحالية قبل البحث عن إشارة جديدة. ترتيب الوقف أولاً محافظ.
    if (active != null) {
      if (activeDir > 0) {
        if (candles[i].low <= active!.stop) {
          active!.exitI = i;
          active!.exitReason = 'وقف';
          active = null;
          activeDir = 0;
        } else if (candles[i].high >= active!.tp2) {
          active!.exitI = i;
          active!.exitReason = 'TP2';
          active = null;
          activeDir = 0;
        }
      } else if (candles[i].high >= active!.stop) {
        active!.exitI = i;
        active!.exitReason = 'وقف';
        active = null;
        activeDir = 0;
      } else if (candles[i].low <= active!.tp2) {
        active!.exitI = i;
        active!.exitReason = 'TP2';
        active = null;
        activeDir = 0;
      }
    }

    // الإصدار الانتقائي لا يدخل من كسر منفرد: يلزم سحب سيولة أولاً ثم كسر
    // هيكل في الاتجاه نفسه خلال نافذة قصيرة، مع شمعة اندفاع. اشتراط السحب
    // والكسر في الشمعة نفسها كان نادراً جداً ويمنع الإشارات الصحيحة عملياً.
    final recentSweep = i - lastSweepI <= sweepWindow ? lastSweepDir : 0;
    final triggerDir = recentSweep;
    final coreAligned = triggerDir != 0 && bos == triggerDir && trend == triggerDir &&
        displacement && composite.abs() >= minScore && composite.sign == triggerDir;
    final optionalAligned = (!volumeReady || volumeDir == triggerDir) &&
        (higherDir == 0 || higherDir == triggerDir);
    if (active == null && coreAligned && optionalAligned) {
        final sweepCandle = candles[lastSweepI];
        final rawStop = triggerDir > 0
          ? math.min(sweepCandle.low, priorLow.isNaN ? sweepCandle.low : priorLow) - a * 0.15
          : math.max(sweepCandle.high, priorHigh.isNaN ? sweepCandle.high : priorHigh) + a * 0.15;
      final risk = (close[i] - rawStop).abs();
      if (risk > a * 0.35 && risk < a * 4.0) {
        final t = QuantumTrade(
          i: i,
          dir: triggerDir,
          entry: close[i],
          stop: rawStop,
          tp1: close[i] + triggerDir * risk * target1R,
          tp2: close[i] + triggerDir * risk * target2R,
          score: composite.abs(),
          setup: 'سحب سيولة + كسر هيكل + اندفاع',
        );
        trades.add(t);
        active = t;
        activeDir = triggerDir;
        lastSweepDir = 0;
        lastSweepI = -1000000;
      }
    }

    // المحور لا يصبح متاحاً إلا بعد اكتمال شموع التأكيد اليمنى.
    final p = i - pivotRight;
    if (p >= pivotLeft) {
      var high = true;
      var low = true;
      for (var j = p - pivotLeft; j <= p + pivotRight; j++) {
        if (j == p) continue;
        if (candles[j].high >= candles[p].high) high = false;
        if (candles[j].low <= candles[p].low) low = false;
      }
      if (high) {
        lastHigh = candles[p].high;
        lastHighI = p;
      }
      if (low) {
        lastLow = candles[p].low;
        lastLowI = p;
      }
    }
    // تجنب تحذير التحليل مع الحفاظ على وضوح أن المحور مرتبط بتاريخه.
    if (lastHighI < 0 && lastLowI < 0) bias[i] = trend;
  }

  return QuantumResult(fast, slow, bias, scores, sweeps, structures, trades);
}
