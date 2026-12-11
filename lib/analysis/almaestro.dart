import '../models.dart';
import 'indicators.dart';

/// نتيجة المايسترو: نسخة مبسطة قابلة للرسم من Flow Core v8.
TradeSignal? buildAlmaestro(List<Candle> c) {
  if (c.length < 60) return null;
  final closes = c.map((x) => x.close).toList();
  final fast = ema(closes, 8), slow = ema(closes, 34), av = atr(c, 14);
  final i = c.length - 1;
  final a = av[i];
  if (!a.isFinite || a <= 0 || fast[i].isNaN || slow[i].isNaN) return null;

  final range = (c[i].high - c[i].low).abs();
  final body = c[i].close - c[i].open;
  final candlePressure = range <= 0 ? 0.0 : (body / range).clamp(-1.0, 1.0);
  final trend = ((fast[i] - slow[i]) / a).clamp(-1.0, 1.0);
  var pressure = 0.0;
  final from = (i - 9).clamp(1, i).toInt();
  for (var k = from; k <= i; k++) {
    final r = (c[k].high - c[k].low).abs();
    if (r > 0) pressure += ((c[k].close - c[k].open) / r).clamp(-1.0, 1.0);
  }
  pressure = (pressure / (i - from + 1)).clamp(-1.0, 1.0);
  final score = (0.5 * pressure + 0.35 * trend + 0.15 * candlePressure).clamp(-1.0, 1.0);
  // لا نترك الخريطة فارغة: عند عدم بلوغ عتبة الضغط، نستخدم اتجاه EMA
  // كخطة سياقية احتياطية حتى يستطيع المستخدم رؤية ENTRY/SL/TP وتبديل الطبقة.
  final dir = score >= 0.18
      ? Direction.buy
      : score <= -0.18
          ? Direction.sell
          : (trend >= 0 ? Direction.buy : Direction.sell);
  final sign = dir == Direction.buy ? 1.0 : -1.0;
  final entry = c[i].close;
  final risk = 1.2 * a;
  final sl = entry - sign * risk;
  final tp1 = entry + sign * risk;
  final tp2 = entry + sign * 2 * risk;
  final tp3 = entry + sign * 3 * risk;
  return TradeSignal(
    direction: dir,
    score: score * 100,
    price: entry,
    entry: entry,
    stopLoss: sl,
    tp1: tp1,
    tp2: tp2,
    tp3: tp3,
    atr: a,
    votes: const [],
    patterns: const [],
    reasons: ['Pressure + Trend + Energy (Flow Core v8)'],
    htfTrend: trend >= 0 ? 1 : -1,
    time: c[i].time,
    grade: dir == Direction.neutral ? 'C' : 'B',
  );
}
