import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class IsResult {
  /// الخط الأخضر السريع (مبني من HH + FR).
  final List<double> green;

  /// الخط الأحمر المرجعي (مبني من FR + EPRO).
  final List<double> red;

  /// حالة الاتجاه لكل شمعة: +1 صعود (الأخضر فوق الأحمر)، -1 هبوط، 0 حياد/تهيئة.
  final List<int> state;

  /// إشارة التقاطع: +1 تقاطع الأخضر فوق الأحمر، -1 تقاطع الأخضر تحت الأحمر، 0 لا يوجد.
  final List<int> signal;

  const IsResult({
    required this.green,
    required this.red,
    required this.state,
    required this.signal,
  });
}

/// يحسب مؤشر IS (الخطين الأخضر والأحمر) انطلاقاً من HH وFR وEPRO.
///
/// يستبعد الشمعة الحية الأخيرة افتراضياً ([includeLastCandle] = false) لئلا
/// تتذبذب القيم قبل إغلاق الشمعة، ويعمل على أي إطار زمني له 50 شمعة فأكثر.
IsResult buildIs(List<Candle> candles, {bool includeLastCandle = false}) {
  final n = candles.length;
  final green = List<double>.filled(n, double.nan);
  final red = List<double>.filled(n, double.nan);
  final state = List<int>.filled(n, 0);
  final signal = List<int>.filled(n, 0);

  final end = includeLastCandle ? n : math.max(0, n - 1).toInt();
  if (end < 50) {
    return IsResult(green: green, red: red, state: state, signal: signal);
  }

  final closedCandles =
      includeLastCandle ? candles : candles.sublist(0, end);
  if (closedCandles.any((c) => !c.close.isFinite)) {
    return IsResult(green: green, red: red, state: state, signal: signal);
  }

  final hh = hhSeries(closedCandles);
  final frRes = buildFr(candles, includeLastCandle: includeLastCandle);
  final eproRes = buildEpro(candles, includeLastCandle: includeLastCandle);
  final fr = frRes.average;
  final epro = eproRes.average;
  final atrV = atr(closedCandles, 14);

  var prevG = double.nan;
  var prevR = double.nan;
  var curState = 0;

  for (var i = 35; i < end; i++) {
    final h = hh[i];
    final f = fr[i];
    final e = epro[i];
    final a = atrV[i];
    if (!h.isFinite || !f.isFinite || !e.isFinite || !a.isFinite || a <= 0) {
      continue;
    }

    final erFr = frRes.efficiencyRatio[i].isFinite
        ? frRes.efficiencyRatio[i].clamp(0.0, 1.0).toDouble()
        : 0.3;
    final erEp = eproRes.efficiencyRatio[i].isFinite
        ? eproRes.efficiencyRatio[i].clamp(0.0, 1.0).toDouble()
        : 0.3;

    // الخط الأخضر: مزيج سريع بين HH وFR يتجاوب مع كفاءة FR
    final wHh = 0.55 + 0.25 * erFr;
    final targetG = wHh * h + (1.0 - wHh) * f;

    // الخط الأحمر: مزيج مرجعي أبطأ بين FR وEPRO يتجاوب مع كفاءة EPRO
    final wEp = 0.65 + 0.20 * (1.0 - erEp);
    final targetR = wEp * e + (1.0 - wEp) * f;

    if (!prevG.isFinite || !prevR.isFinite) {
      prevG = targetG;
      prevR = targetR;
      green[i] = prevG;
      red[i] = prevR;
      continue;
    }

    final alphaG = 0.25 + 0.55 * (erFr * erFr);
    final alphaR = 0.12 + 0.38 * (erEp * erEp);
    final maxStep = 1.8 * a;

    final gVal =
        prevG + maxStep * _isTanh((alphaG * (targetG - prevG)) / maxStep);
    final rVal =
        prevR + maxStep * _isTanh((alphaR * (targetR - prevR)) / maxStep);

    green[i] = gVal;
    red[i] = rVal;

    // تقاطع الخطين مع هامش ارتداد صغير (0.06 ATR) لمنع التذبذب عند الملامسة
    final diff = gVal - rVal;
    final band = 0.06 * a;

    if (curState == 0) {
      if (diff > band) {
        curState = 1;
        signal[i] = 1;
      } else if (diff < -band) {
        curState = -1;
        signal[i] = -1;
      }
    } else if (curState == 1) {
      if (diff < -band) {
        curState = -1;
        signal[i] = -1;
      }
    } else if (curState == -1) {
      if (diff > band) {
        curState = 1;
        signal[i] = 1;
      }
    }

    state[i] = curState;
    prevG = gVal;
    prevR = rVal;
  }

  return IsResult(green: green, red: red, state: state, signal: signal);
}

double _isTanh(double value) {
  if (value >= 20) return 1.0;
  if (value <= -20) return -1.0;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
