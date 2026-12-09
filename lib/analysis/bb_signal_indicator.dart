import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// نتيجة النسخة الأولى من مؤشر Bollinger ذي الخط الواحد.
///
/// signalLine:
///   قيمة موجبة تعني ميلًا صاعدًا، وقيمة سالبة تعني ميلًا هابطًا.
/// trigger:
///   حدث انتقال عند عبور الخط للصفر، وليس إشارة مستمرة في كل شمعة.
class BbSignalResult {
  final List<double> signalLine;
  final List<double> priceLine;
  final List<int> trigger;
  final List<int> bias;
  final List<double> width;

  const BbSignalResult({
    required this.signalLine,
    required this.priceLine,
    required this.trigger,
    required this.bias,
    required this.width,
  });
}

/// يحول Bollinger Bands إلى خط واحد.
///
/// الخط الأساسي هو موضع الإغلاق داخل النطاق:
///   (close - middle) / نصف عرض النطاق.
/// ثم يُضرب في عامل عرض نسبي حتى لا نعطي وزنًا كبيرًا لحركة صغيرة
/// داخل نطاق ضيق جدًا. لا توجد شموع مستقبلية في الحساب.
BbSignalResult buildBbSignal(
  List<Candle> candles, {
  int period = 20,
  double deviation = 2.0,
  int smoothPeriod = 3,
  double minWidthPercent = 0.002,
}) {
  final n = candles.length;
  final line = List<double>.filled(n, double.nan);
  final priceLine = List<double>.filled(n, double.nan);
  final width = List<double>.filled(n, double.nan);
  final trigger = List<int>.filled(n, 0);
  final bias = List<int>.filled(n, 0);
  if (n == 0) {
    return BbSignalResult(
      signalLine: line,
      priceLine: priceLine,
      trigger: trigger,
      bias: bias,
      width: width,
    );
  }

  final close = candles.map((c) => c.close).toList();
  final bands = bollinger(close, period, deviation);
  final raw = List<double>.filled(n, double.nan);

  for (var i = 0; i < n; i++) {
    final mid = bands.mid[i];
    final upper = bands.upper[i];
    final lower = bands.lower[i];
    if (![mid, upper, lower, close[i]].every((v) => v.isFinite) || mid == 0) {
      continue;
    }

    final bandWidth = upper - lower;
    width[i] = bandWidth / mid.abs();
    if (!bandWidth.isFinite || bandWidth <= 0) continue;

    // -1 عند الحد السفلي، 0 عند الوسط، +1 عند الحد العلوي.
    final position = (close[i] - mid) / (bandWidth / 2);
    // اتساع النطاق يرفع الثقة تدريجيًا، لكنه لا يغيّر اتجاه الخط.
    final expansion = math.min(2.0, width[i] / math.max(minWidthPercent, 1e-9));
    final widthFactor = math.sqrt(expansion).clamp(0.35, 1.50).toDouble();
    raw[i] = position.clamp(-2.0, 2.0).toDouble() * widthFactor;
  }

  final smoothed = _smoothValid(raw, smoothPeriod);
  for (var i = 0; i < n; i++) {
    if (smoothed[i].isFinite) {
      line[i] = smoothed[i];
      bias[i] = smoothed[i] > 0 ? 1 : (smoothed[i] < 0 ? -1 : 0);
      if (bands.mid[i].isFinite && bands.upper[i].isFinite &&
          bands.lower[i].isFinite) {
        final halfBand = (bands.upper[i] - bands.lower[i]) / 2;
        priceLine[i] = bands.mid[i] + line[i] * halfBand;
      }
    }
    if (i == 0 || !line[i].isFinite || !line[i - 1].isFinite) continue;
    if (line[i - 1] <= 0 && line[i] > 0) trigger[i] = 1;
    if (line[i - 1] >= 0 && line[i] < 0) trigger[i] = -1;
  }

  return BbSignalResult(
    signalLine: line,
    priceLine: priceLine,
    trigger: trigger,
    bias: bias,
    width: width,
  );
}

List<double> _smoothValid(List<double> values, int period) {
  final out = List<double>.filled(values.length, double.nan);
  final first = values.indexWhere((v) => v.isFinite);
  if (first < 0) return out;
  out[first] = values[first];
  final k = 2 / (period + 1);
  for (var i = first + 1; i < values.length; i++) {
    if (values[i].isFinite) out[i] = values[i] * k + out[i - 1] * (1 - k);
  }
  return out;
}
