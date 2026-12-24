import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

class WpResult {
  /// خط WP الانسيابي المتوهج: السعر فوقه = شراء، السعر تحته = بيع.
  final List<double> line;

  /// حالة كل شمعة: true عندما يكون الإغلاق فوق الخط (شراء)، وfalse تحته (بيع)
  /// مع هامش ارتداد لمنع التذبذب عند ملامسة الخط.
  final List<bool> above;

  /// قوة الانحياز (0..1) لشدة توهج الخط بصرياً.
  final List<double> strength;

  /// إشارات دخول مؤكدة عالية الاحتمال: +1 شراء، -1 بيع، 0 بدون إشارة.
  final List<int> signals;

  const WpResult({
    required this.line,
    required this.above,
    required this.strength,
    required this.signals,
  });
}

/// يحسب مؤشر WP (Smooth Gravity Line) من قائمة الشموع الممررة.
/// يعمل على أي إطار زمني له بيانات كافية (40 شمعة فأكثر) ولا ينظر إلى المستقبل.
WpResult buildWp(List<Candle> candles) {
  final n = candles.length;
  final line = List<double>.filled(n, double.nan);
  final above = List<bool>.filled(n, false);
  final strength = List<double>.filled(n, 0.0);
  final signals = List<int>.filled(n, 0);
  if (n < 40) {
    return WpResult(
      line: line,
      above: above,
      strength: strength,
      signals: signals,
    );
  }

  final atrV = atr(candles, 14);
  const erPeriod = 14;
  const coreLen = 45;
  const offsetMult = 2.0;
  const biasAlpha = 0.11;
  const lineSmooth = 0.25;
  const atrSmoothAlpha = 0.15;
  const hystAtr = 0.20;
  const confirmStrength = 0.25;

  var seedSum = 0.0;
  for (var k = 0; k <= 20; k++) {
    seedSum += candles[k].close;
  }
  final seed = seedSum / 21.0;

  var fast = seed;
  var core = seed;
  var bias = 0.0;
  var prevLine = seed;
  var smoothAtr = double.nan;
  bool? state;
  var armed = 0;

  for (var i = 21; i < n; i++) {
    final net = (candles[i].close - candles[i - erPeriod].close).abs();
    var sum = 0.0;
    for (var k = i - erPeriod + 1; k <= i; k++) {
      sum += (candles[k].close - candles[k - 1].close).abs();
    }
    final er = sum > 0 ? (net / sum).clamp(0.0, 1.0) : 0.0;
    final a = atrV[i].isFinite && atrV[i] > 0
        ? atrV[i]
        : (candles[i].high - candles[i].low).abs() + 1e-9;
    smoothAtr = smoothAtr.isFinite
        ? atrSmoothAlpha * a + (1 - atrSmoothAlpha) * smoothAtr
        : a;

    final af = (2.0 / (coreLen + 1)) * (0.35 + 1.45 * er * er);
    fast = fast + af * (candles[i].close - fast);
    core = core + (2.0 / (coreLen * 1.4 + 1)) * (fast - core);

    final targetBias = _wpTanh((candles[i].close - core) / (1.2 * smoothAtr));
    bias = biasAlpha * targetBias + (1 - biasAlpha) * bias;

    final rawLine = core - bias * offsetMult * smoothAtr;
    final smoothed = lineSmooth * rawLine + (1 - lineSmooth) * prevLine;
    prevLine = smoothed;

    if (i >= 35) {
      final close = candles[i].close;
      final prevState = state;
      if (state == null) {
        state = close >= smoothed;
      } else {
        final band = hystAtr * a;
        if (state && close < smoothed - band) {
          state = false;
        } else if (!state && close > smoothed + band) {
          state = true;
        }
      }
      final erWeight = 0.25 + 0.75 * er;
      final str = (bias.abs() * erWeight).clamp(0.0, 1.0);
      line[i] = smoothed;
      above[i] = state;
      strength[i] = str;

      if (prevState != null && state != prevState) {
        armed = state ? 1 : -1;
      }
      if (armed == 1 &&
          state &&
          str >= confirmStrength &&
          close > candles[i].open) {
        signals[i] = 1;
        armed = 0;
      } else if (armed == -1 &&
          !state &&
          str >= confirmStrength &&
          close < candles[i].open) {
        signals[i] = -1;
        armed = 0;
      }
    }
  }

  return WpResult(
    line: line,
    above: above,
    strength: strength,
    signals: signals,
  );
}

double _wpTanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
