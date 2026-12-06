import 'dart:math' as math;

import '../models.dart';

const int frInitPeriod = 12;
const int frEfficiencyPeriod = 5;
const int frScalePeriod = 10;
const double frRangeMultiplier = 1.5;
const double frAlphaSlow = 0.25;
const double frAlphaFast = 0.90;

class FrResult {
  /// خط FR الواحد، محاذٍ للشموع؛ NaN قبل التهيئة وعند الشمعة الحية.
  final List<double> average;

  /// كفاءة الحركة ER، محاذاة للشموع.
  final List<double> efficiencyRatio;

  /// وسيط التغير المطلق للإغلاق على آخر 10 تغيّرات.
  final List<double> medianAbsChange;

  const FrResult({
    required this.average,
    required this.efficiencyRatio,
    required this.medianAbsChange,
  });
}

/// يبني FR كخط تكيفي أسرع من EPRO، من أسعار الإغلاق فقط.
///
/// يستبعد آخر عنصر افتراضياً لئلا تتغير قيمة الخط أثناء تكون الشمعة الحالية.
/// يستخدم ER لخمس شموع، ووسيط 10 تغيرات مطلقة، وتحديثاً محدوداً بـ tanh.
FrResult buildFr(List<Candle> candles, {bool includeLastCandle = false}) {
  final n = candles.length;
  final average = List<double>.filled(n, double.nan);
  final efficiency = List<double>.filled(n, double.nan);
  final scale = List<double>.filled(n, double.nan);
  final end = includeLastCandle ? n : math.max(0, n - 1).toInt();

  if (end < frInitPeriod) {
    return FrResult(
      average: average,
      efficiencyRatio: efficiency,
      medianAbsChange: scale,
    );
  }

  final closes = [for (var i = 0; i < end; i++) candles[i].close];
  if (closes.any((value) => !value.isFinite)) {
    return FrResult(
      average: average,
      efficiencyRatio: efficiency,
      medianAbsChange: scale,
    );
  }

  for (var i = frEfficiencyPeriod; i < end; i++) {
    var path = 0.0;
    for (var j = i - frEfficiencyPeriod + 1; j <= i; j++) {
      path += (closes[j] - closes[j - 1]).abs();
    }
    final net = (closes[i] - closes[i - frEfficiencyPeriod]).abs();
    efficiency[i] = path > 0 ? (net / path).clamp(0.0, 1.0).toDouble() : 0.0;
  }

  for (var i = frScalePeriod; i < end; i++) {
    final changes = [
      for (var j = i - frScalePeriod + 1; j <= i; j++)
        (closes[j] - closes[j - 1]).abs(),
    ]..sort();
    scale[i] = (changes[frScalePeriod ~/ 2 - 1] + changes[frScalePeriod ~/ 2]) / 2;
  }

  var initialSum = 0.0;
  for (var i = 0; i < frInitPeriod; i++) {
    initialSum += closes[i];
  }
  average[frInitPeriod - 1] = initialSum / frInitPeriod;

  for (var i = frInitPeriod; i < end; i++) {
    final s = scale[i];
    final er = efficiency[i];
    final previous = average[i - 1];
    if (!s.isFinite || !er.isFinite || !previous.isFinite) continue;

    final alpha = frAlphaSlow + (frAlphaFast - frAlphaSlow) * er * er;
    final range = frRangeMultiplier * s;
    final epsilon = math.max(1e-12, closes[i].abs() * 1e-12);
    final normalized = (closes[i] - previous) / (range + epsilon);
    average[i] = previous + alpha * range * _frTanh(normalized);
  }

  return FrResult(
    average: average,
    efficiencyRatio: efficiency,
    medianAbsChange: scale,
  );
}

double _frTanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
