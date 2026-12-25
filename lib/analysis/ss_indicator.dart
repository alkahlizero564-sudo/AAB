import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

class SsResult {
  /// إشارات SS النظيفة المتناوبة: +1 شراء، -1 بيع، 0 لا إشارة.
  final List<int> signals;

  const SsResult({required this.signals});
}

List<double> _ssEma(List<double> values, int period) {
  final n = values.length;
  final out = List<double>.filled(n, double.nan);
  final k = 2.0 / (period + 1.0);
  var prev = double.nan;
  final buf = <double>[];
  for (var i = 0; i < n; i++) {
    final x = values[i];
    if (!x.isFinite) continue;
    if (!prev.isFinite) {
      buf.add(x);
      if (buf.length == period) {
        prev = buf.reduce((a, b) => a + b) / period;
        out[i] = prev;
      }
    } else {
      prev = x * k + prev * (1.0 - k);
      out[i] = prev;
    }
  }
  return out;
}

List<double> _ssWma(List<double> values, int period) {
  final n = values.length;
  final out = List<double>.filled(n, double.nan);
  final denom = period * (period + 1) / 2.0;
  for (var i = period - 1; i < n; i++) {
    var sum = 0.0;
    var ok = true;
    for (var idx = 0; idx < period; idx++) {
      final x = values[i - period + 1 + idx];
      if (!x.isFinite) {
        ok = false;
        break;
      }
      sum += (idx + 1) * x;
    }
    if (ok) out[i] = sum / denom;
  }
  return out;
}

List<double> _ssHma(List<double> values, int period) {
  final half = math.max(2, period ~/ 2);
  final sqrtP = math.max(2, math.sqrt(period).round());
  final w1 = _ssWma(values, half);
  final w2 = _ssWma(values, period);
  final diff = List<double>.generate(
    values.length,
    (i) => (w1[i].isFinite && w2[i].isFinite) ? (2.0 * w1[i] - w2[i]) : double.nan,
  );
  return _ssWma(diff, sqrtP);
}

/// يحسب مؤشر SS (Entropy-Gated Hull + Fisher Confirmation).
/// يعطي إشارات بيع وشراء نظيفة ومتناوبة بدون استباق مستقبلي.
SsResult buildSs(List<Candle> candles) {
  final n = candles.length;
  final signals = List<int>.filled(n, 0);
  if (n < 60) return SsResult(signals: signals);

  const hmaLen = 21;
  const slopeLb = 2;
  const entWin = 20;
  const entMax = 0.89;
  const atrBand = 0.25;
  const maxExt = 2.00;
  const erLen = 14;
  const fishMin = 0.35;
  const minGap = 8;

  final closes = [for (final c in candles) c.close];
  final volumes = [for (final c in candles) c.volume];
  final hma = _ssHma(closes, hmaLen);
  final atrV = atr(candles, 14);
  final volEma = _ssEma(volumes, 20);

  // تدفق الكفاءة الكسرية بتحويل فيشر (بداية نظيفة بـ NaN وحماية للأصول بلا حجم تداول)
  final raw = List<double>.filled(n, double.nan);
  for (var i = erLen + 1; i < n; i++) {
    final net = candles[i].close - candles[i - erLen].close;
    var tot = 0.0;
    for (var k = i - erLen + 1; k <= i; k++) {
      tot += (candles[k].close - candles[k - 1].close).abs();
    }
    final erSigned = tot > 0 ? (net / tot) : 0.0;
    final scale = (volEma[i].isFinite && volEma[i] > 0)
        ? (0.65 + 0.35 * _ssTanh(0.6 * (candles[i].volume / volEma[i])))
        : 1.0;
    final x = (erSigned * scale).clamp(-0.96, 0.96);
    raw[i] = 0.5 * math.log((1.0 + x) / (1.0 - x));
  }
  final fish = _ssEma(raw, 4);

  var state = 0;
  var lastI = -999;
  final startI = math.max(45, hmaLen + 10);
  final log3 = math.log(3.0);

  for (var i = startI; i < n; i++) {
    final a = atrV[i];
    if (!hma[i].isFinite ||
        !hma[i - slopeLb].isFinite ||
        !a.isFinite ||
        a <= 0 ||
        !fish[i].isFinite) {
      continue;
    }

    // إنتروبيا شانون الاتجاهية
    var cDown = 0;
    var cFlat = 0;
    var cUp = 0;
    for (var k = i - entWin + 1; k <= i; k++) {
      final ak = atrV[k];
      final r = (ak.isFinite && ak > 0)
          ? (candles[k].close - candles[k - 1].close) / ak
          : 0.0;
      if (r > 0.25) {
        cUp++;
      } else if (r < -0.25) {
        cDown++;
      } else {
        cFlat++;
      }
    }

    var ent = 0.0;
    for (final c in [cDown, cFlat, cUp]) {
      if (c > 0) {
        final p = c / entWin;
        ent -= p * math.log(p);
      }
    }
    ent /= log3;

    if (ent > entMax || (i - lastI) < minGap) continue;

    final close = candles[i].close;
    final dist = close - hma[i];
    // فلتر عدم المطاردة: تجنب الدخول إذا ابتعد السعر كثيراً عن خط Hull
    if (state <= 0 &&
        dist > atrBand * a &&
        dist < maxExt * a &&
        hma[i] > hma[i - slopeLb] &&
        fish[i] > fishMin) {
      state = 1;
      signals[i] = 1;
      lastI = i;
    } else if (state >= 0 &&
        -dist > atrBand * a &&
        -dist < maxExt * a &&
        hma[i] < hma[i - slopeLb] &&
        fish[i] < -fishMin) {
      state = -1;
      signals[i] = -1;
      lastI = i;
    }
  }

  return SsResult(signals: signals);
}

double _ssTanh(double value) {
  if (value > 20.0) return 1.0;
  if (value < -20.0) return -1.0;
  final e2 = math.exp(2.0 * value);
  return (e2 - 1.0) / (e2 + 1.0);
}
