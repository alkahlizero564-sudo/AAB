import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';
import 'levels.dart';
import 'pro.dart' show marketStructure;
import 'smc.dart';
import 'z_structure.dart';

/// أقل مسافة موحدة بين إشارات ZA في الشارت والاختبار والتنبيهات.
const int zaSignalGap = 3;
const int zaTrendSmoothPeriod = 20;

/// نتيجة مؤشر ZA. لا يعتبر الاتجاه وحده إشارة دخول؛ الإشارة لا تظهر إلا بعد
/// إغلاق الشمعة التي حققت سحب السيولة ورفضت منطقة FVG أو Order Block نشطة.
class ZaResult {
  final List<ChartMark> marks;
  final int signal; // إشارة آخر شمعة مغلقة فقط: +1 شراء، -1 بيع، 0 لا إشارة
  final int buyCount;
  final int sellCount;
  final int latestBias;
  final int latestTs;
  final String status;

  const ZaResult({
    required this.marks,
    required this.signal,
    required this.buyCount,
    required this.sellCount,
    required this.latestBias,
    required this.latestTs,
    required this.status,
  });
}

/// يختبر آخر [scanBars] شمعة مغلقة فقط؛ لا يستخدم أي شموع مستقبلية.
/// قاعدة ZA الأساسية: سحب قاع/قمة قريب ثم إغلاق عائد ورفض FVG/OB؛
/// تتضافر معها داخلياً درجة الاتجاه والحجم والبنية ومستويات السيولة المتساوية.
ZaResult analyzeZa(
  List<Candle> candles, {
  int sweepLookback = 15,
  int scanBars = 240,
  int zoneLookback = 180,
  bool requireFib = false,
  bool requireCandleConfirmation = false,
  bool requireZDirection = false,
  bool requireNearSwing = false,
}) {
  const empty = ZaResult(
    marks: [],
    signal: 0,
    buyCount: 0,
    sellCount: 0,
    latestBias: 0,
    latestTs: 0,
    status: 'بيانات غير كافية',
  );
  if (candles.length < 60) return empty;

  // نتجاهل آخر شمعة لأنها قد تكون ما زالت تتكوّن، وبذلك لا تظهر إشارات
  // متغيرة داخل الشمعة الحية.
  final lastClosed = candles.length - 2;
  if (lastClosed < 40) return empty;
  final first = math.max(40, lastClosed - scanBars + 1).toInt();
  final zStates = requireZDirection ? zStructureStates(candles) : null;
  final trendStates = zaSmoothedTrendStates(candles);
  final marks = <ChartMark>[];
  var lastMarkIndex = -100000;

  for (var i = first; i <= lastClosed; i++) {
    final bias = zaSignalAt(
      candles,
      i,
      sweepLookback: sweepLookback,
      zoneLookback: zoneLookback,
      requireFib: requireFib,
      requireCandleConfirmation: requireCandleConfirmation,
      requireZDirection: requireZDirection,
      requireNearSwing: requireNearSwing,
      zStates: zStates,
      trendStates: trendStates,
    );
    if (bias == 0) continue;

    // منع تكدس العلامات على تحركات متقاربة جداً.
    if (i - lastMarkIndex < zaSignalGap) continue;
    marks.add(ChartMark(candles[i].ts, bias, 'ZA'));
    lastMarkIndex = i;
  }

  final buys = marks.where((m) => m.bias > 0).length;
  final sells = marks.length - buys;
  final latest = marks.isEmpty ? null : marks.last;
  final currentSignal = latest != null && latest.ts == candles[lastClosed].ts
      ? latest.bias
      : 0;
  final status = currentSignal > 0
      ? 'ZA: شراء مؤكد عند آخر شمعة مغلقة'
      : currentSignal < 0
          ? 'ZA: بيع مؤكد عند آخر شمعة مغلقة'
          : 'لا توجد إشارة ZA على آخر شمعة مغلقة';
  final filters = [
    if (requireFib) 'Fibonacci',
    if (requireCandleConfirmation) 'تأكيد الشمعة',
    if (requireZDirection) 'اتجاه الدوائر',
    if (requireNearSwing) 'قرب الدخول من القمة/القاع',
  ];
  final filterLabel = filters.isEmpty ? 'المنطق الموحد' : 'المنطق الموحد + ${filters.join(' + ')}';

  return ZaResult(
    marks: marks,
    signal: currentSignal,
    buyCount: buys,
    sellCount: sells,
    latestBias: latest?.bias ?? 0,
    latestTs: latest?.ts ?? 0,
    status: '$status • $filterLabel • تاريخياً: $buys شراء / $sells بيع',
  );
}

/// إشارة الشمعة [i] باستخدامها والشموع السابقة فقط؛ لا يقرأ أي سعر مستقبلي.
int zaSignalAt(
  List<Candle> candles,
  int i, {
  int sweepLookback = 15,
  int zoneLookback = 180,
  bool requireFib = false,
  bool requireCandleConfirmation = false,
  bool requireZDirection = false,
  bool requireNearSwing = false,
  List<int>? zStates,
  List<int>? trendStates,
}) {
  if (i < 40 || i >= candles.length) return 0;
  final bar = candles[i];
  if (!bar.open.isFinite || !bar.close.isFinite || !bar.high.isFinite ||
      !bar.low.isFinite || bar.high < bar.low) {
    return 0;
  }

  final sweepFrom = math.max(0, i - sweepLookback).toInt();
  var priorHigh = -double.infinity;
  var priorLow = double.infinity;
  for (var j = sweepFrom; j < i; j++) {
    priorHigh = math.max(priorHigh, candles[j].high);
    priorLow = math.min(priorLow, candles[j].low);
  }
  if (!priorHigh.isFinite || !priorLow.isFinite) return 0;

  final sweptLow = bar.low < priorLow && bar.close > priorLow;
  final sweptHigh = bar.high > priorHigh && bar.close < priorHigh;
  if (sweptLow == sweptHigh) return 0;
  final bias = sweptLow ? 1 : -1;
  if ((bias > 0 && bar.close <= bar.open) ||
      (bias < 0 && bar.close >= bar.open)) {
    return 0;
  }
  if (requireCandleConfirmation && !_strongDirectionalClose(bar, bias)) return 0;
  // المناطق وFibonacci الإضافي وVolume Profile تُحسب من السياق السابق فقط.
  final from = math.max(0, i - zoneLookback).toInt();
  final history = candles.sublist(from, i);
  if (history.length < 40) return 0;
  final atrSeries = atr(history, 14);
  final atrNow = atrSeries.isEmpty ? double.nan : atrSeries.last;
  if (!atrNow.isFinite || atrNow <= 0) return 0;
  // EQH/EQL are scored as part of the core decision. Levels are derived only
  // from confirmed pivots in history before this signal candle.
  final equalLiquiditySweep = equalLevels(history, atrNow).any((z) {
    final level = (z.top + z.bottom) / 2;
    if (bias > 0 && z.kind == 'EQL') {
      return bar.low < level && bar.close > level;
    }
    if (bias < 0 && z.kind == 'EQH') {
      return bar.high > level && bar.close < level;
    }
    return false;
  });
  if (requireNearSwing) {
    // فكرة King عن قرب الدخول من قمة/قاع محلي: لا نمرر نموذج King نفسه
    // لأنه مدرّب على Mp؛ نختبر هذا العامل الشفاف مستقلاً على ZA.
    final nearFrom = math.max(0, i - 4).toInt();
    var swingHigh = -double.infinity;
    var swingLow = double.infinity;
    for (var j = nearFrom; j <= i; j++) {
      swingHigh = math.max(swingHigh, candles[j].high);
      swingLow = math.min(swingLow, candles[j].low);
    }
    final distance = bias > 0 ? bar.close - swingLow : swingHigh - bar.close;
    if (!distance.isFinite || distance < 0 || distance > 0.75 * atrNow) return 0;
  }

  bool rejected(Zone z) {
    if (z.bias != bias || z.top <= z.bottom) return false;
    if (bar.low > z.top || bar.high < z.bottom) return false;
    final midpoint = (z.top + z.bottom) / 2;
    return bias > 0 ? bar.close >= midpoint : bar.close <= midpoint;
  }

  final fvgTouched = fairValueGaps(history, atrSeries).any(rejected);
  final obTouched = orderBlocks(history).any(rejected);
  if (!fvgTouched && !obTouched) return 0;
  if (requireZDirection) {
    final state = zStates != null && i < zStates.length
        ? zStates[i]
        : zStructureStates(candles.sublist(0, i + 1)).last;
    if (state != bias) return 0;
  }

  if (requireFib) {
    final fib = fibonacci(history, look: 120);
    if (fib == null || fibVote(bar.close, fib).$1 != bias) return 0;
  }

  // Unified ZA confluence score: core sweep + zone rejection, then native
  // contributions from smoothed trend, estimated OHLCV volume profile,
  // equal-level liquidity, and BOS/CHoCH. No ProfitAlgo/LuxAlgo toggles.
  var score = 2.4 + (obTouched ? 0.8 : 0) + (fvgTouched ? 0.65 : 0);
  if (obTouched && fvgTouched) score += 0.2;

  final trend = trendStates != null && i < trendStates.length
      ? trendStates[i]
      : zaSmoothedTrendStates(candles.sublist(0, i + 1)).last;
  if (trend == bias) {
    score += 0.75;
  } else if (trend == -bias) {
    score -= 0.35;
  }

  final vp = buildVp(history, look: 150, bins: 30);
  var vpBias = 0;
  if (vp != null) {
    final band = vp.vah - vp.val;
    vpBias = bar.close > vp.poc ||
            (bar.low <= vp.val + 0.25 * band && bar.close > vp.val)
        ? 1
        : bar.close < vp.poc ||
                (bar.high >= vp.vah - 0.25 * band && bar.close < vp.vah)
            ? -1
            : 0;
  }
  if (vpBias == bias) {
    score += 0.55;
  } else if (vpBias == -bias) {
    score -= 0.3;
  }

  if (equalLiquiditySweep) score += 0.6;

  final structure = marketStructure(candles.sublist(math.max(0, i - 180).toInt(), i + 1));
  if (structure.breakDir == bias) {
    score += structure.choch ? 1.0 : 0.7;
  } else if (structure.breakDir == -bias) {
    score -= 0.45;
  }
  if (_strongDirectionalClose(bar, bias)) score += 0.3;

  // Threshold applies to the combined strategy, not to any single component.
  if (score < 2.7) return 0;
  return bias;
}

/// حالة اتجاه سببية مُنعّمة تدخل في درجة ZA الموحدة.
/// تستخدم مرشح low-pass من الدرجة الثانية وتقرأ الشمعة الحالية وما قبلها فقط.
/// هذا تنفيذ أصلي مستوحى من الوصف العام، لا ينسخ خوارزمية ProfitAlgo الخاصة.
List<int> zaSmoothedTrendStates(List<Candle> candles, {int period = zaTrendSmoothPeriod}) {
  if (candles.isEmpty) return const [];
  final p = math.max(3, period).toDouble();
  final a = math.exp(-math.sqrt2 * math.pi / p);
  final c2 = 2 * a * math.cos(math.sqrt2 * math.pi / p);
  final c3 = -a * a;
  final c1 = 1 - c2 - c3;
  final smooth = List<double>.filled(candles.length, double.nan);
  final states = List<int>.filled(candles.length, 0);
  for (var i = 0; i < candles.length; i++) {
    final close = candles[i].close;
    if (!close.isFinite) continue;
    if (i < 2) {
      smooth[i] = close;
      continue;
    }
    final prevClose = candles[i - 1].close;
    final prev1 = smooth[i - 1];
    final prev2 = smooth[i - 2];
    if (!prevClose.isFinite || !prev1.isFinite || !prev2.isFinite) {
      smooth[i] = close;
      continue;
    }
    smooth[i] = c1 * (close + prevClose) / 2 + c2 * prev1 + c3 * prev2;
    if (!smooth[i].isFinite) continue;
    if (close > smooth[i] && smooth[i] > smooth[i - 1]) {
      states[i] = 1;
    } else if (close < smooth[i] && smooth[i] < smooth[i - 1]) {
      states[i] = -1;
    }
  }
  return states;
}

/// جسم واضح وإغلاق قرب طرف الشمعة لتأكيد شمعة رفض ذات زخم.
bool _strongDirectionalClose(Candle bar, int bias) {
  final range = bar.high - bar.low;
  if (!range.isFinite || range <= 0) return false;
  final bodyRatio = (bar.close - bar.open).abs() / range;
  final closePosition = (bar.close - bar.low) / range;
  return bias > 0
      ? bodyRatio >= 0.5 && closePosition >= 0.7
      : bodyRatio >= 0.5 && closePosition <= 0.3;
}
