import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

const int etTrendPeriod = 32;
const int etRangePeriod = 20;
const int etVisualPricePeriod = 21;
const int etFieldSmoothPeriod = 5;
const double etDirectionThreshold = 0.06;
const int etSignalSpacing = 8;
const double etStopRangeMultiplier = 1.0;
const double etTargetR = 1.1;

class EtSignal {
  final int i;
  final int dir; // +1 BUY, -1 SELL
  final double entry;
  final double stop;
  final double target;

  const EtSignal({
    required this.i,
    required this.dir,
    required this.entry,
    required this.stop,
    required this.target,
  });
}

class EtResult {
  /// الخط البصري الواحد، ويُترك فارغاً على الشمعة الحية.
  final List<double> line;

  /// المجال الداخلي بعد التنعيم، مستقل عن موضع الخط البصري.
  final List<double> field;

  /// اتجاه المجال واسع المدى المستخدم كفلتر للإشارة.
  final List<double> trend;

  final List<EtSignal> signals;

  const EtResult({
    required this.line,
    required this.field,
    required this.trend,
    required this.signals,
  });
}

/// ET: مجال مركب من الدفع والرفض والتماسك والطاقة.
///
/// الحساب لا يستخدم أي شمعة مستقبلية: آخر عنصر مستبعد افتراضياً لأنه قد يكون
/// قيد التكوّن. الخط البصري منفصل عن شروط الإشارة: EMA(close,21) مزاح بمجال
/// EMA(5) وبمقياس EMA(range,20)، حتى يبقى أهدأ وأبطأ من حركة السعر.
EtResult buildEt(List<Candle> candles, {bool includeLastCandle = false}) {
  final n = candles.length;
  final line = List<double>.filled(n, double.nan);
  final field = List<double>.filled(n, double.nan);
  final trend = List<double>.filled(n, double.nan);
  if (n < etTrendPeriod + etRangePeriod + 2) {
    return EtResult(line: line, field: field, trend: trend, signals: const []);
  }

  final end = includeLastCandle ? n : math.max(0, n - 1).toInt();
  final closes = [for (var i = 0; i < end; i++) candles[i].close];
  final ranges = [
    for (var i = 0; i < end; i++)
      math.max(candles[i].high - candles[i].low, 1e-12).toDouble(),
  ];
  final rangeEma = ema(ranges, etRangePeriod);
  final raw = List<double>.filled(n, double.nan);
  // نقطة بدء محايدة حتى لا تنتشر NaN داخل EMA(5)؛ السعر نفسه لا يظهر قبل EMA(21).
  raw[0] = 0.0;

  for (var i = 1; i < end; i++) {
    final candle = candles[i];
    final r = ranges[i];
    final body = (candle.close - candle.open) / r;
    final upperWick = candle.high - math.max(candle.open, candle.close);
    final lowerWick = math.min(candle.open, candle.close) - candle.low;
    final rejection = (lowerWick - upperWick) / r;
    final impulse = (candle.close - candles[i - 1].close) / r;
    final energy = impulse.abs();
    final baseline = rangeEma[i];
    final compression = baseline.isFinite
        ? (1.0 - (r / math.max(baseline, 1e-12))).clamp(-1.0, 1.0).toDouble()
        : 0.0;

    // أوزان ثابتة: دفع + رفض + تماسك + طاقة، ثم ضغط ناعم إلى [-1, 1].
    final composite =
        0.34 * body + 0.26 * impulse + 0.20 * rejection + 0.10 * compression +
            0.10 * (energy * (impulse >= 0 ? 1 : -1));
    raw[i] = _etTanh(composite);
  }

  final smooth = ema(raw, etFieldSmoothPeriod);
  final priceBase = ema(closes, etVisualPricePeriod);
  for (var i = 0; i < end; i++) {
    if (smooth[i].isFinite) field[i] = smooth[i];
    final base = priceBase[i];
    final width = rangeEma[i];
    if (base.isFinite && width.isFinite && smooth[i].isFinite) {
      line[i] = base + 1.35 * smooth[i] * width;
    }
    if (i >= etTrendPeriod && rangeEma[i].isFinite) {
      trend[i] = ((closes[i] - closes[i - etTrendPeriod]) /
              math.max(rangeEma[i], 1e-12))
          .clamp(-1.0, 1.0)
          .toDouble();
    }
  }

  final signals = <EtSignal>[];
  var lastSignal = -etSignalSpacing;
  // i < end guarantees that the live candle never produces a signal.
  for (var i = math.max(etTrendPeriod + etFieldSmoothPeriod, 1).toInt();
      i < end;
      i++) {
    if (!field[i].isFinite || !field[i - 1].isFinite || !trend[i].isFinite) {
      continue;
    }
    if (i - lastSignal < etSignalSpacing) continue;
    final buy = field[i - 1] <= etDirectionThreshold &&
        field[i] > etDirectionThreshold &&
        trend[i] > etDirectionThreshold;
    final sell = field[i - 1] >= -etDirectionThreshold &&
        field[i] < -etDirectionThreshold &&
        trend[i] < -etDirectionThreshold;
    if (!buy && !sell) continue;

    final entry = candles[i].close;
    final risk = etStopRangeMultiplier * rangeEma[i];
    if (!entry.isFinite || !risk.isFinite || risk <= 0) continue;
    final dir = buy ? 1 : -1;
    final stop = entry - dir * risk;
    final target = entry + dir * etTargetR * risk;
    signals.add(EtSignal(
      i: i,
      dir: dir,
      entry: entry,
      stop: stop,
      target: target,
    ));
    lastSignal = i;
  }

  return EtResult(line: line, field: field, trend: trend, signals: signals);
}

double _etTanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final e = math.exp(2 * value);
  return (e - 1) / (e + 1);
}
