import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// إشارة EDGE CORE v14. الحساب مستقل عن NOVA وAOR وAM.
class EdgeCoreSignal {
  final int index;
  final int direction;
  final double entry, stopLoss, tp1, tp2, tp3, atr;
  final double momentum, efficiency;

  const EdgeCoreSignal({
    required this.index,
    required this.direction,
    required this.entry,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.atr,
    required this.momentum,
    required this.efficiency,
  });

  bool get isBuy => direction > 0;
}

/// EDGE CORE v14: زخم مطبّع بالتذبذب + EMA21/89 + كفاءة الحركة + توافق HTF.
/// لا توجد إعدادات اختيارية للمستخدم؛ هذه هي المعادلة التي اجتازت OOS.
List<EdgeCoreSignal> edgeCoreSignals(
  List<Candle> candles, {
  List<Candle>? higher,
  bool includeLastCandle = false,
}) {
  const atrPeriod = 14;
  const fastPeriod = 21;
  const slowPeriod = 89;
  final n = candles.length;
  final end = includeLastCandle ? n : n - 1;
  final out = <EdgeCoreSignal>[];
  if (n < 110 || end <= 100) return out;

  final closes = [for (final x in candles) x.close];
  final av = atr(candles, atrPeriod);
  final fast = ema(closes, fastPeriod);
  final slow = ema(closes, slowPeriod);
  final volume = _sma([for (final x in candles) x.volume], 20);
  final atrBase = _sma([for (final x in av) x.isFinite ? x : 0.0], 80);
  final higherDir = _higherDirections(candles, higher);
  var last = -10000;

  for (var i = 100; i < end; i++) {
    if (![av[i], fast[i], slow[i], atrBase[i]].every((x) => x.isFinite)) continue;
    final a = av[i];
    if (a <= 0 || atrBase[i] <= 0) continue;
    final vr = a / atrBase[i];
    final roc = (closes[i] - closes[i - 8]) / a;
    var path = 0.0;
    for (var k = i - 9; k <= i; k++) path += (closes[k] - closes[k - 1]).abs();
    final efficiency = path > 0 ? (closes[i] - closes[i - 10]).abs() / path : 0.0;
    var upMove = 0.0, downMove = 0.0;
    for (var k = i - 5; k <= i; k++) {
      upMove += math.max(closes[k] - closes[k - 1], 0);
      downMove += math.max(closes[k - 1] - closes[k], 0);
    }
    final dm = upMove + downMove > 0
        ? (upMove - downMove) / (upMove + downMove)
        : 0.0;
    final look = vr >= 1 ? 12 : 18;
    var hi = -double.infinity, lo = double.infinity;
    for (var k = i - look; k < i; k++) {
      hi = math.max(hi, candles[k].high);
      lo = math.min(lo, candles[k].low);
    }
    final bar = candles[i];
    final range = math.max(bar.high - bar.low, 1e-12);
    final body = (bar.close - bar.open).abs();
    final volumeOk = !volume[i].isFinite || volume[i] <= 0 || bar.volume >= volume[i];
    final common = efficiency >= .35 && body >= .40 * a && volumeOk;
    final bull = common &&
        bar.close > hi &&
        roc >= 1.00 &&
        dm >= .22 &&
        fast[i] > slow[i] &&
        fast[i] > fast[i - 5] &&
        higherDir[i] == 1 &&
        (bar.high - bar.close) / range <= .20;
    final bear = common &&
        bar.close < lo &&
        roc <= -1.00 &&
        dm <= -.22 &&
        fast[i] < slow[i] &&
        fast[i] < fast[i - 5] &&
        higherDir[i] == -1 &&
        (bar.close - bar.low) / range <= .20;
    if (!(bull || bear) || i - last < 12) continue;

    final direction = bull ? 1 : -1;
    final mult = (1.25 + (1 - vr) * .25).clamp(1.05, 1.55).toDouble();
    final stop = direction > 0 ? bar.low - mult * a : bar.high + mult * a;
    final risk = (bar.close - stop) * direction;
    if (risk <= 0 || risk > 3.5 * a) continue;
    final entry = bar.close;
    final tp1 = entry + direction * risk;
    final tp2 = entry + direction * 1.5 * risk;
    final tp3 = entry + direction * 2 * risk;
    out.add(EdgeCoreSignal(
      index: i,
      direction: direction,
      entry: entry,
      stopLoss: stop,
      tp1: tp1,
      tp2: tp2,
      tp3: tp3,
      atr: a,
      momentum: roc,
      efficiency: efficiency,
    ));
    last = i;
  }
  return out;
}

List<double> _sma(List<double> values, int period) {
  final out = List<double>.filled(values.length, double.nan);
  for (var i = period - 1; i < values.length; i++) {
    var total = 0.0;
    for (var j = i - period + 1; j <= i; j++) total += values[j];
    out[i] = total / period;
  }
  return out;
}

List<int> _higherDirections(List<Candle> candles, List<Candle>? higher) {
  final out = List<int>.filled(candles.length, 1);
  if (higher == null || higher.length < 90) return out;
  final hc = [for (final x in higher) x.close];
  final hf = ema(hc, 21), hs = ema(hc, 89);
  var hi = 0;
  for (var i = 0; i < candles.length; i++) {
    while (hi + 1 < higher.length && !higher[hi + 1].time.isAfter(candles[i].time)) hi++;
    if (hi >= higher.length || !hf[hi].isFinite || !hs[hi].isFinite) {
      out[i] = 0;
      continue;
    }
    out[i] = hf[hi] > hs[hi] && higher[hi].close > hs[hi]
        ? 1
        : hf[hi] < hs[hi] && higher[hi].close < hs[hi]
            ? -1
            : 0;
  }
  return out;
}
