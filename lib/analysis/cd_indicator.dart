import '../models.dart';
import 'indicators.dart' show ema, atr;

/// CD (Candle Direction): اتجاه شمعة اليوم الحالية ثم دخول من الفريم الأصغر.
/// مستقل عن GH وNOVA وGF. يعتمد على افتتاح اليوم، تثبيت الاتجاه،
/// تصحيح EMA21، ثم شمعة استئناف مع مستويات ATR.
class CdSignal {
  final int index;
  final int direction; // +1 شراء، -1 بيع
  final double dayOpen;
  final double entry, stopLoss, tp1, tp2, tp3;

  const CdSignal({
    required this.index,
    required this.direction,
    required this.dayOpen,
    required this.entry,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.tp3,
  });

  bool get isBuy => direction > 0;
}

class CdSnapshot {
  final List<CdSignal> signals;
  final List<double> flowLine;
  final double dayOpen;
  final int dayDirection;

  const CdSnapshot({
    required this.signals,
    required this.flowLine,
    required this.dayOpen,
    required this.dayDirection,
  });
}

CdSnapshot buildCd(
  List<Candle> candles, {
  String timeframe = '5m',
  List<Candle>? daily,
}) {
  if (candles.isEmpty) {
    return const CdSnapshot(
      signals: [],
      flowLine: [],
      dayOpen: double.nan,
      dayDirection: 0,
    );
  }
  final n = candles.length;
  final closes = candles.map((e) => e.close).toList();
  final atrV = atr(candles, 14);
  final e9 = ema(closes, 9), e21 = ema(closes, 21);
  final flowLine = List<double>.generate(
    n,
    (i) => e9[i].isFinite && e21[i].isFinite
        ? .62 * e9[i] + .38 * e21[i]
        : double.nan,
  );
  final volume = candles.map((e) => e.volume).toList();
  final volAvg = List<double>.filled(n, double.nan);
  for (var i = 19; i < n; i++) {
    var sum = 0.0;
    for (var j = i - 19; j <= i; j++) sum += volume[j];
    volAvg[i] = sum / 20;
  }

  // ATR يومي سابق تقريبي محسوب من الأيام المتاحة، دون استخدام المستقبل.
  final dayKey = <DateTime>[];
  final dayOpen = List<double>.filled(n, double.nan);
  final dayIndex = <DateTime, int>{};
  final dailyByDay = <DateTime, Candle>{};
  for (final candle in daily ?? const <Candle>[]) {
    final t = DateTime.utc(candle.time.year, candle.time.month, candle.time.day);
    dailyByDay[t] = candle;
  }
  for (var i = 0; i < n; i++) {
    final t = DateTime.utc(candles[i].time.year, candles[i].time.month, candles[i].time.day);
    var di = dayIndex[t];
    if (di == null) {
      di = dayKey.length;
      dayIndex[t] = di;
      dayKey.add(t);
    }
    dayOpen[i] = dailyByDay[t]?.open ?? candles[i].open;
    // تعيين افتتاح اليوم لأول شمعة فقط ثم نسخه لبقية اليوم.
    if (i == 0 || dayIndex[DateTime.utc(candles[i - 1].time.year, candles[i - 1].time.month, candles[i - 1].time.day)] != di) {
      dayOpen[i] = dailyByDay[t]?.open ?? candles[i].open;
    } else {
      dayOpen[i] = dayOpen[i - 1];
    }
  }
  final dHigh = <double>[], dLow = <double>[];
  DateTime? lastDay;
  for (final c in candles) {
    final t = DateTime.utc(c.time.year, c.time.month, c.time.day);
    if (lastDay == null || t != lastDay) {
      dHigh.add(c.high); dLow.add(c.low); lastDay = t;
    } else {
      dHigh[dHigh.length - 1] = dHigh.last > c.high ? dHigh.last : c.high;
      dLow[dLow.length - 1] = dLow.last < c.low ? dLow.last : c.low;
    }
  }
  for (var d = 0; d < dayKey.length; d++) {
    final reference = dailyByDay[dayKey[d]];
    if (reference != null) {
      dHigh[d] = reference.high;
      dLow[d] = reference.low;
    }
  }
  final dailyAtr = <double?>[];
  for (var d = 0; d < dHigh.length; d++) {
    if (d < 1) { dailyAtr.add(null); continue; }
    var sum = 0.0;
    final count = d < 14 ? d : 14;
    for (var j = d - count; j < d; j++) sum += dHigh[j] - dLow[j];
    dailyAtr.add(sum / count);
  }
  final dayNum = List<int>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final t = DateTime.utc(candles[i].time.year, candles[i].time.month, candles[i].time.day);
    dayNum[i] = dayIndex[t]!;
  }

  final persist = timeframe == '1m' ? 60 : (timeframe == '15m' ? 4 : 12);
  final cooldown = timeframe == '1m' ? 30 : (timeframe == '15m' ? 4 : 12);
  final out = <CdSignal>[];
  var lastSignal = -100000;
  for (var i = 40; i < n - 1; i++) {
    if (!atrV[i].isFinite || !e9[i].isFinite || !e21[i].isFinite || !volAvg[i].isFinite) continue;
    final d = dayNum[i];
    if (d <= 0 || dailyAtr[d] == null) continue;
    final bias = closes[i] > dayOpen[i] ? 1 : (closes[i] < dayOpen[i] ? -1 : 0);
    if (bias == 0 || (closes[i] - dayOpen[i]).abs() < .40 * dailyAtr[d]!) continue;
    if (i < persist || dayNum[i - persist + 1] != d) continue;
    var stable = true;
    for (var j = i - persist + 1; j <= i; j++) {
      final b = closes[j] > dayOpen[j] ? 1 : (closes[j] < dayOpen[j] ? -1 : 0);
      if (b != bias) { stable = false; break; }
    }
    if (!stable || i - lastSignal < cooldown) continue;
    final a = atrV[i];
    var pullback = false;
    for (var j = i - 3; j <= i; j++) {
      if (bias > 0 && candles[j].low <= e21[j] + .25 * a) pullback = true;
      if (bias < 0 && candles[j].high >= e21[j] - .25 * a) pullback = true;
    }
    final body = (candles[i].close - candles[i].open).abs();
    final range = (candles[i].high - candles[i].low).clamp(1e-9, double.infinity).toDouble();
    final bullish = bias > 0 && pullback && closes[i] > candles[i - 3].high && e9[i] > e21[i] && closes[i] > e9[i] && body >= .35 * a && (candles[i].high - closes[i]) / range <= .25 && volume[i] >= volAvg[i];
    final bearish = bias < 0 && pullback && closes[i] < candles[i - 3].low && e9[i] < e21[i] && closes[i] < e9[i] && body >= .35 * a && (closes[i] - candles[i].low) / range <= .25 && volume[i] >= volAvg[i];
    if (!bullish && !bearish) continue;
    final dir = bullish ? 1 : -1;
    final entry = candles[i + 1].open;
    final stop = dir > 0 ? candles[i].low - .8 * a : candles[i].high + .8 * a;
    final risk = (entry - stop) * dir;
    if (risk <= 0 || risk > 3 * a) continue;
    out.add(CdSignal(index: i, direction: dir, dayOpen: dayOpen[i], entry: entry, stopLoss: stop, tp1: entry + dir * risk, tp2: entry + dir * 1.5 * risk, tp3: entry + dir * 2 * risk));
    lastSignal = i;
  }
  final currentBias = closes.last > dayOpen.last ? 1 : (closes.last < dayOpen.last ? -1 : 0);
  return CdSnapshot(
    signals: out,
    flowLine: flowLine,
    dayOpen: dayOpen.last,
    dayDirection: currentBias,
  );
}
