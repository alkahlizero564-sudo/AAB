import 'dart:math' as math;

import '../models.dart';

const int eproInitPeriod = 30;
const int eproEfficiencyPeriod = 10;
const int eproScalePeriod = 20;
const double eproRangeMultiplier = 2.5;

class EproResult {
  /// المتوسط M، محاذٍ للشموع؛ القيم قبل التهيئة أو لشمعة غير محسوبة هي NaN.
  final List<double> average;

  /// ER_t محاذٍ للشموع.
  final List<double> efficiencyRatio;

  /// S_t: وسيط التغير المطلق للإغلاق على 20 تغيراً.
  final List<double> medianAbsChange;

  const EproResult({
    required this.average,
    required this.efficiencyRatio,
    required this.medianAbsChange,
  });
}

/// يبني EPRO من أسعار الإغلاق فقط.
///
/// في الاستخدام المعتاد يستبعد آخر عنصر في [candles] لأنه الشمعة الحالية غير
/// المكتملة في التطبيق. يمرر [includeLastCandle] فقط في الاختبارات أو بعد
/// تأكيد اكتمال الشمعة من مصدر البيانات.
EproResult buildEpro(
  List<Candle> candles, {
  bool includeLastCandle = false,
}) {
  final n = candles.length;
  final average = List<double>.filled(n, double.nan);
  final efficiency = List<double>.filled(n, double.nan);
  final scale = List<double>.filled(n, double.nan);
  final end = includeLastCandle ? n : math.max(0, n - 1).toInt();

  if (end < eproInitPeriod) {
    return EproResult(
      average: average,
      efficiencyRatio: efficiency,
      medianAbsChange: scale,
    );
  }

  double? firstValid;
  for (var i = 0; i < end; i++) {
    final value = candles[i].close;
    if (value.isFinite) {
      firstValid = value;
      break;
    }
  }
  if (firstValid == null) {
    return EproResult(
      average: average,
      efficiencyRatio: efficiency,
      medianAbsChange: scale,
    );
  }
  var lastValid = firstValid;
  final closes = List<double>.filled(end, firstValid);
  for (var i = 0; i < end; i++) {
    final value = candles[i].close;
    if (value.isFinite) {
      lastValid = value;
    }
    closes[i] = lastValid;
  }

  for (var i = eproEfficiencyPeriod; i < end; i++) {
    var path = 0.0;
    for (var j = i - eproEfficiencyPeriod + 1; j <= i; j++) {
      path += (closes[j] - closes[j - 1]).abs();
    }
    final net = (closes[i] - closes[i - eproEfficiencyPeriod]).abs();
    efficiency[i] = path > 0 ? (net / path).clamp(0.0, 1.0).toDouble() : 0.0;
  }

  for (var i = eproScalePeriod; i < end; i++) {
    final changes = [
      for (var j = i - eproScalePeriod + 1; j <= i; j++)
        (closes[j] - closes[j - 1]).abs(),
    ]..sort();
    scale[i] = (changes[eproScalePeriod ~/ 2 - 1] +
            changes[eproScalePeriod ~/ 2]) /
        2;
  }

  var initialSum = 0.0;
  for (var i = 0; i < eproInitPeriod; i++) {
    initialSum += closes[i];
  }
  average[eproInitPeriod - 1] = initialSum / eproInitPeriod;

  const alphaFast = 2.0 / (3.0 + 1.0);
  const alphaSlow = 2.0 / (30.0 + 1.0);
  for (var i = eproInitPeriod; i < end; i++) {
    final s = scale[i];
    final er = efficiency[i];
    final previous = average[i - 1];
    if (!s.isFinite || !er.isFinite || !previous.isFinite) continue;

    final alpha = alphaSlow + (alphaFast - alphaSlow) * er * er;
    final range = eproRangeMultiplier * s;
    final epsilon = math.max(1e-12, closes[i].abs() * 1e-12);
    final normalized = (closes[i] - previous) / (range + epsilon);
    average[i] = previous + alpha * range * _tanh(normalized);
  }

  return EproResult(
    average: average,
    efficiencyRatio: efficiency,
    medianAbsChange: scale,
  );
}

double _tanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
