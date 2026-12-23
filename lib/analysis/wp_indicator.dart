import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

class WpResult {
  /// خط WP الانسيابي المتوهج: السعر فوقه = شراء، السعر تحته = بيع.
  final List<double> line;

  /// حالة كل شمعة: true عندما يكون الإغلاق فوق أو عند الخط (شراء)، وfalse تحته (بيع).
  final List<bool> above;

  const WpResult({required this.line, required this.above});
}

/// يحسب مؤشر WP (Smooth Gravity Line) من قائمة الشموع الممررة.
/// يعمل على أي إطار زمني له بيانات كافية (40 شمعة فأكثر) ولا ينظر إلى المستقبل.
WpResult buildWp(List<Candle> candles) {
  final n = candles.length;
  final line = List<double>.filled(n, double.nan);
  final above = List<bool>.filled(n, false);
  if (n < 40) return WpResult(line: line, above: above);

  final atrV = atr(candles, 14);
  const erPeriod = 14;
  const coreLen = 45;
  const offsetMult = 2.6;
  const biasAlpha = 0.08;
  const lineSmooth = 0.25;

  var fast = candles[20].close;
  var core = candles[20].close;
  var bias = 0.0;
  var prevLine = candles[20].close;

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

    final af = (2.0 / (coreLen + 1)) * (0.35 + 1.45 * er * er);
    fast = fast + af * (candles[i].close - fast);
    core = core + (2.0 / (coreLen * 1.4 + 1)) * (fast - core);

    final targetBias = _wpTanh((candles[i].close - core) / (1.2 * a));
    bias = biasAlpha * targetBias + (1 - biasAlpha) * bias;

    final rawLine = core - bias * offsetMult * a;
    final smoothed = lineSmooth * rawLine + (1 - lineSmooth) * prevLine;
    prevLine = smoothed;

    if (i >= 35) {
      line[i] = smoothed;
      above[i] = candles[i].close >= smoothed;
    }
  }

  return WpResult(line: line, above: above);
}

double _wpTanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
