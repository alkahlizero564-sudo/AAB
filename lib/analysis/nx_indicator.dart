import 'dart:math' as math;

import '../models.dart';

class NxResult {
  /// إشارات NX المؤكدة والمتناوبة على الخط المتحرك: +1 شراء، -1 بيع، 0 لا إشارة.
  final List<int> signals;

  /// الخط الموجي المتحرك الانسيابي؛ يصعد مع إشارة الشراء ويهبط مع إشارة البيع.
  final List<double> line;

  /// اتجاه الموجة الحالية لكل شمعة: +1 موجة شراء صاعدة، -1 موجة بيع هابطة، 0 قبل التهيئة.
  final List<int> trend;

  /// شدة توهج الخط (0..1) حسب سرعة الموجة نسبةً لتذبذب Garman-Klass.
  final List<double> energy;

  const NxResult({
    required this.signals,
    required this.line,
    required this.trend,
    required this.energy,
  });
}

List<double> _nxEma(List<double> values, int period) {
  final n = values.length;
  final out = List<double>.filled(n, double.nan);
  if (period < 1 || n < period) return out;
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

/// يحسب مؤشر NX (Garman-Klass SuperSmoother Hysteresis Wave).
///
/// يبني خطاً موجياً متحركاً فائق الانسيابية من مرشح Ehlers SuperSmoother ثنائي القطب
/// محكوماً بهامش ارتداد تذبذب الشمعة الكاملة لـ Garman-Klass (OHLC)، فتظهر إشارة
/// الشراء (+1) عند انعطاف الموجة للصعود وإشارة البيع (-1) عند انعطافها للهبوط
/// بدون أي استباق مستقبلي.
NxResult buildNx(List<Candle> candles) {
  final n = candles.length;
  final signals = List<int>.filled(n, 0);
  final line = List<double>.filled(n, double.nan);
  final trend = List<int>.filled(n, 0);
  final energy = List<double>.filled(n, 0.0);

  if (n < 50) {
    return NxResult(
      signals: signals,
      line: line,
      trend: trend,
      energy: energy,
    );
  }

  const ssPeriod = 11.0;
  const gkLen = 14;
  const revK = 1.35;
  const pullbackDamp = 0.26;
  const minGap = 8;

  final c2 = 2.0 * math.log(2.0) - 1.0;
  final inv4Ln2 = 1.0 / (4.0 * math.log(2.0));
  final varRaw = List<double>.filled(n, double.nan);
  final logC = List<double>.filled(n, 0.0);

  var lastValidLogC = 0.0;
  var hasValidClose = false;
  for (var i = 0; i < n; i++) {
    final b = candles[i];
    if (b.close.isFinite && b.close > 0) {
      lastValidLogC = math.log(math.max(b.close, 1e-9));
      hasValidClose = true;
    } else if (!hasValidClose) {
      return NxResult(
        signals: signals,
        line: line,
        trend: trend,
        energy: energy,
      );
    }
    logC[i] = lastValidLogC;

    if (b.open.isFinite &&
        b.high.isFinite &&
        b.low.isFinite &&
        b.close.isFinite &&
        b.low > 0 &&
        b.open > 0 &&
        b.close > 0 &&
        b.high >= b.low) {
      final hl = math.log(b.high / b.low);
      final co = math.log(b.close / b.open);
      var v = 0.5 * hl * hl - c2 * co * co;
      if (v <= 1e-12) {
        v = hl * hl * inv4Ln2;
      }
      varRaw[i] = math.max(v, 1e-10);
    } else {
      varRaw[i] = 1e-10;
    }
  }

  final varEma = _nxEma(varRaw, gkLen);

  // مرشح Ehlers SuperSmoother ثنائي القطب على الأسعار اللوغاريتمية
  final a1 = math.exp(-1.41421356 * math.pi / ssPeriod);
  final b1 = 2.0 * a1 * math.cos(1.41421356 * math.pi / ssPeriod);
  final c2Coef = b1;
  final c3Coef = -(a1 * a1);
  final c1Coef = 1.0 - c2Coef - c3Coef;

  final ss = List<double>.from(logC);
  for (var i = 2; i < n; i++) {
    ss[i] =
        c1Coef * 0.5 * (logC[i] + logC[i - 1]) +
        c2Coef * ss[i - 1] +
        c3Coef * ss[i - 2];
  }

  final startI = math.max(25, ssPeriod.round() + 5);
  var wLog = ss[startI];
  var peakLog = wLog;
  var troughLog = wLog;
  var state = ss[startI] >= ss[startI - 1] ? 1 : -1;
  var lastFlip = -999;

  for (var i = startI; i < n; i++) {
    final ve = varEma[i];
    if (!ve.isFinite || ve <= 0) continue;

    final sg = math.sqrt(ve);
    final sCur = ss[i];
    final sPrev = ss[i - 1];
    final thresh = revK * sg;

    if (state == 1) {
      if (sCur > peakLog) peakLog = sCur;
      if ((peakLog - sCur) >= thresh &&
          sCur < sPrev &&
          (i - lastFlip) >= minGap) {
        state = -1;
        signals[i] = -1;
        lastFlip = i;
        troughLog = sCur;
        wLog = 0.72 * sCur + 0.28 * wLog;
      } else {
        if (sCur >= wLog) {
          wLog = wLog + 0.78 * (sCur - wLog);
        } else {
          wLog = wLog + pullbackDamp * (sCur - wLog);
        }
      }
    } else {
      if (sCur < troughLog) troughLog = sCur;
      if ((sCur - troughLog) >= thresh &&
          sCur > sPrev &&
          (i - lastFlip) >= minGap) {
        state = 1;
        signals[i] = 1;
        lastFlip = i;
        peakLog = sCur;
        wLog = 0.72 * sCur + 0.28 * wLog;
      } else {
        if (sCur <= wLog) {
          wLog = wLog + 0.78 * (sCur - wLog);
        } else {
          wLog = wLog + pullbackDamp * (sCur - wLog);
        }
      }
    }

    line[i] = math.exp(wLog);
    trend[i] = state;
    final vel = (sCur - sPrev).abs() / math.max(sg, 1e-9);
    energy[i] = (vel * 1.6).clamp(0.30, 1.0);
  }

  return NxResult(
    signals: signals,
    line: line,
    trend: trend,
    energy: energy,
  );
}
