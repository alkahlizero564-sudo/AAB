import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// مؤشر سيولة مستقل: sweep + reclaim مع عامل سياقي واحد على الأقل.
/// يحسب العلامات على الشموع المغلقة فقط، ولا يقرأ أي شمعة بعد الإشارة.
const int liquiditySignalGap = 4;
const int _sweepLookback = 20;
const int _contextLookback = 60;
const int _scanBars = 320;

List<ChartMark> liquidityChartMarks(List<Candle> candles) {
  if (candles.length < 64) return const [];
  final lastClosed = candles.length - 2;
  if (lastClosed < 60) return const [];
  final atrs = atr(candles, 14);
  final first = math.max(60, lastClosed - _scanBars + 1).toInt();
  final marks = <ChartMark>[];
  var lastMark = -100000;

  for (var i = first; i <= lastClosed; i++) {
    final bar = candles[i];
    final a = atrs[i - 1]; // ATR متاح قبل شمعة الإشارة
    if (!a.isFinite || a <= 0 || bar.high <= bar.low) continue;
    final start = i - _sweepLookback;
    if (start < 0) continue;
    var priorHigh = -double.infinity;
    var priorLow = double.infinity;
    for (var j = start; j < i; j++) {
      priorHigh = math.max(priorHigh, candles[j].high);
      priorLow = math.min(priorLow, candles[j].low);
    }

    final sweptLow = bar.low < priorLow && bar.close > priorLow;
    final sweptHigh = bar.high > priorHigh && bar.close < priorHigh;
    if (sweptLow == sweptHigh) continue;
    final bias = sweptLow ? 1 : -1;
    // شمعة ذات إغلاق عائد واتجاهي؛ لا يكفي مجرد لمس المستوى.
    if ((bias > 0 && bar.close <= bar.open) ||
        (bias < 0 && bar.close >= bar.open)) continue;
    final sweepDepth = bias > 0 ? priorLow - bar.low : bar.high - priorHigh;
    if (sweepDepth <= 0 || sweepDepth > 0.8 * a) continue;

    final range = bar.high - bar.low;
    final bodyRatio = (bar.close - bar.open).abs() / range;
    final closePosition = (bar.close - bar.low) / range;
    var contextScore = 0;
    if (bodyRatio >= 0.35 &&
        (bias > 0 ? closePosition >= 0.65 : closePosition <= 0.35)) {
      contextScore++;
    }

    // كسر مصغر: الشمعة تغلق خارج نطاق آخر خمس شموع السابقة.
    var microHigh = -double.infinity;
    var microLow = double.infinity;
    for (var j = math.max(0, i - 5).toInt(); j < i; j++) {
      microHigh = math.max(microHigh, candles[j].high);
      microLow = math.min(microLow, candles[j].low);
    }
    if (bias > 0 ? bar.close > microHigh : bar.close < microLow) {
      contextScore++;
    }

    // تجمّع سيولة تقريبي حول المستوى المسحوب، محسوب من تاريخ سابق فقط.
    var nearbyLevels = 0;
    for (var j = math.max(0, i - _contextLookback).toInt(); j < i; j++) {
      final level = bias > 0 ? candles[j].low : candles[j].high;
      final sweptLevel = bias > 0 ? priorLow : priorHigh;
      if ((level - sweptLevel).abs() <= 0.15 * a) nearbyLevels++;
    }
    if (nearbyLevels >= 2) contextScore++;

    // قاعدة متوازنة ثابتة: سحب/عودة + شمعة اتجاهية + أحد تأكيدات السياق.
    if (contextScore < 1 || i - lastMark < liquiditySignalGap) continue;
    marks.add(ChartMark(candles[i].ts, bias,
        bias > 0 ? 'سيولة شراء' : 'سيولة بيع'));
    lastMark = i;
  }
  return marks;
}
