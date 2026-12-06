import 'dart:math' as math;

import '../models.dart';

const int eproInitPeriod = 30;
const int eproEfficiencyPeriod = 10;
const int eproScalePeriod = 20;
const double eproMinEfficiency = 0.25;
const double eproSignalBand = 0.15;
const double eproRangeMultiplier = 2.5;

class EproSignal {
  final int index;
  final int direction; // +1 = buy, -1 = sell

  const EproSignal(this.index, this.direction);

  bool get isBuy => direction > 0;
}

class EproResult {
  /// المتوسط M، محاذٍ للشموع؛ القيم قبل التهيئة أو لشمعة غير محسوبة هي NaN.
  final List<double> average;

  /// ER_t محاذٍ للشموع.
  final List<double> efficiencyRatio;

  /// S_t: وسيط التغير المطلق للإغلاق على 20 تغيراً.
  final List<double> medianAbsChange;

  /// الإشارات المؤكدة فقط، مرتبة زمنياً.
  final List<EproSignal> signals;

  const EproResult({
    required this.average,
    required this.efficiencyRatio,
    required this.medianAbsChange,
    required this.signals,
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
  final signals = <EproSignal>[];
  final end = includeLastCandle ? n : math.max(0, n - 1).toInt();

  if (end < eproInitPeriod) {
    return EproResult(
      average: average,
      efficiencyRatio: efficiency,
      medianAbsChange: scale,
      signals: signals,
    );
  }

  final closes = [for (var i = 0; i < end; i++) candles[i].close];
  if (closes.any((value) => !value.isFinite)) {
    return EproResult(
      average: average,
      efficiencyRatio: efficiency,
      medianAbsChange: scale,
      signals: signals,
    );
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

    if (i < eproInitPeriod + 2 || s <= 0) continue;
    final previousGap = closes[i - 1] - average[i - 1];
    final currentGap = closes[i] - average[i];
    final previousBand = eproSignalBand * scale[i - 1];
    final currentBand = eproSignalBand * s;
    final rising = average[i] > average[i - 3];
    final falling = average[i] < average[i - 3];

    if (er >= eproMinEfficiency && rising &&
        previousGap <= previousBand && currentGap > currentBand) {
      signals.add(EproSignal(i, 1));
    } else if (er >= eproMinEfficiency && falling &&
        previousGap >= -previousBand && currentGap < -currentBand) {
      signals.add(EproSignal(i, -1));
    }
  }

  return EproResult(
    average: average,
    efficiencyRatio: efficiency,
    medianAbsChange: scale,
    signals: signals,
  );
}

double _tanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
