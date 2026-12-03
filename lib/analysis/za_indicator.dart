import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';
import 'smc.dart';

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
/// قواعد الإشارة: سحب قاع/قمة آخر [sweepLookback] شمعة ثم إغلاق عائد، مع
/// شمعة رفض تتفاعل مع FVG أو OB نشطة محسوبة من البيانات السابقة للإشارة.
ZaResult analyzeZa(
  List<Candle> candles, {
  int sweepLookback = 20,
  int scanBars = 240,
  int zoneLookback = 180,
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
  final marks = <ChartMark>[];
  var lastMarkIndex = -100000;

  for (var i = first; i <= lastClosed; i++) {
    final bar = candles[i];
    if (bar.high < bar.low || bar.close.isNaN || bar.high.isNaN || bar.low.isNaN) {
      continue;
    }

    final sweepFrom = math.max(0, i - sweepLookback).toInt();
    var priorHigh = -double.infinity;
    var priorLow = double.infinity;
    for (var j = sweepFrom; j < i; j++) {
      priorHigh = math.max(priorHigh, candles[j].high);
      priorLow = math.min(priorLow, candles[j].low);
    }
    if (!priorHigh.isFinite || !priorLow.isFinite) continue;

    final sweptLow = bar.low < priorLow && bar.close > priorLow;
    final sweptHigh = bar.high > priorHigh && bar.close < priorHigh;
    // إذا سُحبت السيولة من الجهتين في الشمعة نفسها فالاتجاه ملتبس؛ لا إشارة.
    if (sweptLow == sweptHigh) continue;
    final bias = sweptLow ? 1 : -1;
    if ((bias > 0 && bar.close <= bar.open) ||
        (bias < 0 && bar.close >= bar.open)) {
      continue;
    }

    // كل المناطق تُحسب من شموع سابقة فقط. النافذة المحدودة تقلل الكلفة
    // وتحافظ على استخدام أحدث بنية سوقية.
    final from = math.max(0, i - zoneLookback).toInt();
    final history = candles.sublist(from, i);
    if (history.length < 40) continue;
    final atrSeries = atr(history, 14);
    final atrNow = atrSeries.isEmpty ? double.nan : atrSeries.last;
    if (atrNow.isNaN || atrNow <= 0) continue;

    bool rejected(Zone z) {
      if (z.bias != bias || z.top <= z.bottom) return false;
      final touched = bar.low <= z.top && bar.high >= z.bottom;
      if (!touched) return false;
      final midpoint = (z.top + z.bottom) / 2;
      return bias > 0 ? bar.close >= midpoint : bar.close <= midpoint;
    }

    final fvgTouched = fairValueGaps(history, atrSeries).any(rejected);
    final obTouched = orderBlocks(history).any(rejected);
    // سحب السيولة شرط أساسي، ويجب أن يتزامن معه رفض منطقة من نوع FVG أو OB.
    if (!fvgTouched && !obTouched) continue;

    // منع تكدس العلامات على تحركات متقاربة جداً.
    if (i - lastMarkIndex < 3) continue;
    marks.add(ChartMark(bar.ts, bias, 'ZA'));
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

  return ZaResult(
    marks: marks,
    signal: currentSignal,
    buyCount: buys,
    sellCount: sells,
    latestBias: latest?.bias ?? 0,
    latestTs: latest?.ts ?? 0,
    status: '$status • تاريخياً: $buys شراء / $sells بيع',
  );
}
