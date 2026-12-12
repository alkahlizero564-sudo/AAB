import '../models.dart';
import 'indicators.dart';

/// نتيجة المايسترو: Flow Core v8 مع تثبيت آخر خطة تداول.
TradeSignal? buildAlmaestro(List<Candle> c) {
  if (c.length < 60) return null;
  final closes = c.map((x) => x.close).toList();
  final fast = ema(closes, 8), slow = ema(closes, 34), av = atr(c, 14);

  (double, double, double) metric(int i) {
    final a = av[i];
    if (!a.isFinite || a <= 0 || fast[i].isNaN || slow[i].isNaN) {
      return (0, 0, a);
    }
    final range = (c[i].high - c[i].low).abs();
    final body = c[i].close - c[i].open;
    final candlePressure = range <= 0 ? 0.0 : (body / range).clamp(-1.0, 1.0);
    final trend = ((fast[i] - slow[i]) / a).clamp(-1.0, 1.0);
    var pressure = 0.0;
    final from = (i - 9).clamp(1, i).toInt();
    for (var k = from; k <= i; k++) {
      final r = (c[k].high - c[k].low).abs();
      if (r > 0) {
        pressure += ((c[k].close - c[k].open) / r).clamp(-1.0, 1.0);
      }
    }
    pressure = (pressure / (i - from + 1)).clamp(-1.0, 1.0);
    final score = (0.5 * pressure + 0.35 * trend + 0.15 * candlePressure).clamp(-1.0, 1.0);
    return (score, trend, a);
  }

  TradeSignal makePlan(int i, double score, double trend, double a) {
    final dir = score >= 0.18 ? Direction.buy : Direction.sell;
    final sign = dir == Direction.buy ? 1.0 : -1.0;
    final entry = c[i].close;
    final risk = 1.2 * a;
    return TradeSignal(
      direction: dir,
      score: score * 100,
      price: entry,
      entry: entry,
      stopLoss: entry - sign * risk,
      tp1: entry + sign * risk,
      tp2: entry + sign * 2 * risk,
      tp3: entry + sign * 3 * risk,
      atr: a,
      votes: const [],
      patterns: const [],
      reasons: const ['Pressure + Trend + Energy (Flow Core v8)', 'الخطة ثابتة حتى الوقف أو TP3'],
      htfTrend: trend >= 0 ? 1 : -1,
      time: c[i].time,
      grade: 'B',
    );
  }

  TradeSignal? active;
  for (var i = 60; i < c.length; i++) {
    if (av[i].isNaN || !av[i].isFinite) continue;
    if (active != null) {
      final buy = active.direction == Direction.buy;
      final hitStop = buy ? c[i].low <= active.stopLoss : c[i].high >= active.stopLoss;
      final hitFinalTarget = buy ? c[i].high >= active.tp3 : c[i].low <= active.tp3;
      // لا نعكس الخطة أثناء الصفقة؛ نغلقها فقط عند الوقف أو الهدف النهائي.
      if (!hitStop && !hitFinalTarget) {
        // وجود خطة مفتوحة يمنع تماماً فحص أو إنشاء إشارة معاكسة.
        continue;
      }
      // أُغلقت الخطة في هذه الشمعة. لا نفتح صفقة جديدة من نفس الشمعة؛
      // حتى لا تظهر انعكاسة فورية قبل أن تبدأ شمعة جديدة.
      active = null;
      continue;
    }
    if (active == null) {
      final (score, trend, a) = metric(i);
      if (score >= 0.18 || score <= -0.18) {
        active = makePlan(i, score, trend, a);
      }
    }
  }

  if (active != null) return active;

  // إذا لم توجد صفقة مكتملة الشروط، نعرض خطة سياقية ثابتة مبنية على آخر شمعة.
  final i = c.length - 1;
  final (score, trend, a) = metric(i);
  if (!a.isFinite || a <= 0) return null;
  final fallbackScore = score == 0 ? (trend >= 0 ? 0.18 : -0.18) : score;
  return makePlan(i, fallbackScore, trend, a);
}
