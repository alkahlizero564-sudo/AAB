import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'indicators.dart';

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

  double? firstValid;
  for (var i = 0; i < end; i++) {
    final value = candles[i].close;
    if (value.isFinite) {
      firstValid = value;
      break;
    }
  }
  if (firstValid == null) {
    return FrResult(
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

/// يحسب حالة تقاطع FR مع EPRO (+1 صاعد، -1 هابط، 0 غير مهيأ) مع هامش ارتداد
/// متكيف مع الكفاءة وبوابة مضادة للتذبذب لمنع وميض اللون في الأسواق العرضية.
/// لا ينظر إلى المستقبل ويستبعد الشمعة الحية ما لم يُمرر [includeLastCandle].
List<int> buildFrRegime(
  List<Candle> candles, {
  EproResult? epro,
  FrResult? fr,
  bool includeLastCandle = false,
}) {
  final n = candles.length;
  final regime = List<int>.filled(n, 0);
  final end = includeLastCandle ? n : math.max(0, n - 1).toInt();
  if (end < eproInitPeriod) return regime;

  final e = epro ?? buildEpro(candles, includeLastCandle: includeLastCandle);
  final f = fr ?? buildFr(candles, includeLastCandle: includeLastCandle);
  final atrV = atr(candles, 14);

  var state = 0;
  for (var i = 0; i < end; i++) {
    final fv = f.average[i];
    final ev = e.average[i];
    if (!fv.isFinite || !ev.isFinite) continue;

    if (state == 0) {
      state = fv >= ev ? 1 : -1;
      regime[i] = state;
      continue;
    }

    final a = atrV[i].isFinite && atrV[i] > 0
        ? atrV[i]
        : (candles[i].high - candles[i].low).abs() + 1e-9;
    final erE = e.efficiencyRatio[i].isFinite
        ? e.efficiencyRatio[i].clamp(0.0, 1.0)
        : 0.3;
    final erF = f.efficiencyRatio[i].isFinite
        ? f.efficiencyRatio[i].clamp(0.0, 1.0)
        : 0.3;
    final avgEr = 0.5 * (erE + erF);
    final band = (0.10 + 0.25 * (1.0 - avgEr)) * a;

    if (state <= 0 && fv > ev + band && avgEr >= 0.16) {
      state = 1;
    } else if (state >= 0 && fv < ev - band && avgEr >= 0.16) {
      state = -1;
    }
    regime[i] = state;
  }
  return regime;
}
