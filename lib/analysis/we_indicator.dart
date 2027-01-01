import 'dart:math' as math;

import '../models.dart';

class WeResult {
  /// درجة جودة الإعداد محوّلة إلى المجال [-100, 100].
  final List<double> score;

  /// EMA20 التي تُستخدم كخط WE ومرجع الخروج.
  final List<double> line;

  /// خط الخروج المساند؛ يساوي EMA20 وفق قاعدة الخروج المعتمدة.
  final List<double> trail;

  /// حالة الصفقة: true بعد دخول شراء، وتبقى حتى إغلاق أسفل EMA20.
  final List<bool> bullish;

  /// إشارات الدخول والخروج: +1 شراء، -1 خروج/بيع، 0 بلا إشارة.
  final List<int> signals;

  const WeResult({
    required this.score,
    required this.line,
    required this.trail,
    required this.bullish,
    required this.signals,
  });
}

/// WE — جودة اختراق الانضغاط (Squeeze Quality Score).
///
/// إشارة الدخول: خروج من انضغاط Bollinger/Keltner مع إغلاق فوق أعلى قمة
/// للعشرين شمعة السابقة، ودرجة جودة Q لا تقل عن 0.60. الخروج عند إغلاق
/// أسفل EMA20. الإشارة تُحسب عند الإغلاق؛ التنفيذ الفعلي يكون في الشمعة التالية.
WeResult buildWe(List<Candle> candles) {
  final n = candles.length;
  final score = List<double>.filled(n, double.nan);
  final line = List<double>.filled(n, double.nan);
  final trail = List<double>.filled(n, double.nan);
  final bullish = List<bool>.filled(n, false);
  final signals = List<int>.filled(n, 0);
  if (n == 0) {
    return WeResult(
      score: score,
      line: line,
      trail: trail,
      bullish: bullish,
      signals: signals,
    );
  }

  // تطهير مدخلات OHLCV حتى لا تنتشر NaN/Infinity إلى بقية السلسلة.
  final close = List<double>.filled(n, 0.0);
  final high = List<double>.filled(n, 0.0);
  final low = List<double>.filled(n, 0.0);
  final volume = List<double>.filled(n, 0.0);
  var lastClose = candles.first.close.isFinite ? candles.first.close : 0.0;
  for (var i = 0; i < n; i++) {
    final c = candles[i];
    if (c.close.isFinite) lastClose = c.close;
    close[i] = lastClose;
    final h = c.high.isFinite ? c.high : lastClose;
    final l = c.low.isFinite ? c.low : lastClose;
    high[i] = math.max(math.max(h, l), lastClose).toDouble();
    low[i] = math.min(math.min(h, l), lastClose).toDouble();
    volume[i] = c.volume.isFinite && c.volume > 0 ? c.volume : 0.0;
  }

  // pandas ewm(adjust=False,min_periods=p) المستخدَم في اختبار Q.
  final ema20 = _weEma(close, 20);
  final ema50 = _weEma(close, 50);
  final atr14 = _weAtr(high, low, close, 14);
  final bbWidth = List<double>.filled(n, double.nan);
  final squeeze = List<bool>.filled(n, false);
  for (var i = 19; i < n; i++) {
    var mean = 0.0;
    for (var j = i - 19; j <= i; j++) {
      mean += close[j];
    }
    mean /= 20.0;
    var variance = 0.0;
    for (var j = i - 19; j <= i; j++) {
      final d = close[j] - mean;
      variance += d * d;
    }
    bbWidth[i] = 4.0 * math.sqrt(variance / 20.0);
    if (atr14[i].isFinite && atr14[i] > 0) {
      squeeze[i] = bbWidth[i] < 3.0 * atr14[i];
    }
  }

  // robust z-score للحجم اللوغاريتمي: median وMAD من الماضي فقط.
  final logVolume = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    if (volume[i] > 0) logVolume[i] = math.log(volume[i]);
  }
  final priorLogMedian = List<double>.filled(n, double.nan);
  final historicalDeviation = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    final first = math.max(0, i - 30).toInt();
    final prior = <double>[];
    for (var j = first; j < i; j++) {
      if (logVolume[j].isFinite) prior.add(logVolume[j]);
    }
    if (prior.length >= 20) {
      final med = _weMedian(prior);
      priorLogMedian[i] = med;
      if (i > 0 && logVolume[i - 1].isFinite) {
        historicalDeviation[i] = (logVolume[i - 1] - med).abs();
      }
    }
  }

  var inPosition = false;
  for (var i = 0; i < n; i++) {
    line[i] = ema20[i];
    trail[i] = ema20[i];

    var quality = double.nan;
    final depthIndex = i - 1;
    if (depthIndex >= 19 && atr14[depthIndex].isFinite && atr14[depthIndex] > 0) {
      final compressionDepth =
          (1.0 - bbWidth[depthIndex] / (3.0 * atr14[depthIndex]))
              .clamp(0.0, 1.0)
              .toDouble();
      final span = high[i] - low[i];
      final clv = span > 0
          ? ((2.0 * close[i] - high[i] - low[i]) / span)
              .clamp(-1.0, 1.0)
              .toDouble()
          : 0.0;
      final closeQuality = (1.0 + clv) * 0.5;

      var volumeZ = 0.0;
      final med = priorLogMedian[i];
      if (logVolume[i].isFinite && med.isFinite) {
        final deviations = <double>[];
        // rolling(30) على الانحرافات التاريخية، شاملاً انحراف الشمعة السابقة.
        final devStart = math.max(0, i - 29).toInt();
        for (var j = devStart; j <= i; j++) {
          if (historicalDeviation[j].isFinite) {
            deviations.add(historicalDeviation[j]);
          }
        }
        if (deviations.length >= 20) {
          final mad = _weMedian(deviations);
          if (mad > 0) {
            volumeZ = ((logVolume[i] - med) / (1.4826 * mad))
                .clamp(-4.0, 4.0)
                .toDouble();
          }
        }
      }
      final volumeQuality = (1.0 + _weTanh(volumeZ / 2.0)) * 0.5;

      var trendQuality = 0.5;
      if (atr14[i].isFinite && atr14[i] > 0 && ema20[i].isFinite &&
          ema50[i].isFinite && i >= 3 && ema20[i - 3].isFinite) {
        final trend = (0.60 * _weTanh((ema20[i] - ema50[i]) / atr14[i]) +
                0.40 * _weTanh((ema20[i] - ema20[i - 3]) / (0.7 * atr14[i])))
            .clamp(-1.0, 1.0)
            .toDouble();
        trendQuality = (1.0 + trend) * 0.5;
      }

      quality = 0.25 * compressionDepth +
          0.25 * volumeQuality +
          0.25 * closeQuality +
          0.25 * trendQuality;
      if (quality.isFinite) score[i] = (2.0 * quality - 1.0) * 100.0;
    }

    final previousHigh = i >= 20
        ? high.sublist(i - 20, i).reduce((a, b) => math.max(a, b).toDouble())
        : double.nan;
    final isRelease = i > 0 && squeeze[i - 1] && !squeeze[i];
    final breakout = previousHigh.isFinite && close[i] > previousHigh;
    final entry = isRelease && breakout && quality.isFinite && quality >= 0.60;

    if (inPosition) {
      if (ema20[i].isFinite && close[i] < ema20[i]) {
        inPosition = false;
        signals[i] = -1;
      }
    } else if (entry) {
      inPosition = true;
      signals[i] = 1;
    }
    bullish[i] = inPosition;
  }

  return WeResult(
    score: score,
    line: line,
    trail: trail,
    bullish: bullish,
    signals: signals,
  );
}

List<double> _weEma(List<double> values, int period) {
  final out = List<double>.filled(values.length, double.nan);
  if (values.isEmpty) return out;
  final alpha = 2.0 / (period + 1.0);
  var current = values.first;
  for (var i = 0; i < values.length; i++) {
    if (i > 0) current = alpha * values[i] + (1.0 - alpha) * current;
    if (i >= period - 1) out[i] = current;
  }
  return out;
}

List<double> _weAtr(List<double> high, List<double> low, List<double> close, int period) {
  final n = close.length;
  final out = List<double>.filled(n, double.nan);
  if (n < period) return out;
  final tr = List<double>.filled(n, 0.0);
  tr[0] = high[0] - low[0];
  for (var i = 1; i < n; i++) {
    tr[i] = math.max(
      high[i] - low[i],
      math.max((high[i] - close[i - 1]).abs(), (low[i] - close[i - 1]).abs()),
    ).toDouble();
  }
  var current = 0.0;
  for (var i = 0; i < period; i++) {
    current += tr[i];
  }
  current /= period;
  out[period - 1] = current;
  for (var i = period; i < n; i++) {
    current = (current * (period - 1) + tr[i]) / period;
    out[i] = current;
  }
  return out;
}

double _weMedian(List<double> values) {
  if (values.isEmpty) return double.nan;
  final sorted = List<double>.from(values)..sort();
  final middle = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[middle]
      : (sorted[middle - 1] + sorted[middle]) * 0.5;
}

double _weTanh(double value) {
  if (value.isNaN) return 0.0;
  if (!value.isFinite) return value.isNegative ? -1.0 : 1.0;
  if (value >= 20.0) return 1.0;
  if (value <= -20.0) return -1.0;
  final exp = math.exp(2.0 * value);
  return (exp - 1.0) / (exp + 1.0);
}
