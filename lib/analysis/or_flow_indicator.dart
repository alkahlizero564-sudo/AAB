import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

double _tanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final e = math.exp(2 * value);
  return (e - 1) / (e + 1);
}

class OrFlowPoint {
  final double spine;
  final double upper;
  final double lower;
  final double pressure;
  final double atr;

  const OrFlowPoint({
    required this.spine,
    required this.upper,
    required this.lower,
    required this.pressure,
    required this.atr,
  });

  static const empty = OrFlowPoint(
    spine: double.nan,
    upper: double.nan,
    lower: double.nan,
    pressure: double.nan,
    atr: double.nan,
  );
}

class OrFlowSignal {
  final int i;
  final int dir; // +1 BUY, -1 SELL
  const OrFlowSignal(this.i, this.dir);
}

class OrFlowResult {
  final List<OrFlowPoint> points;
  final List<OrFlowSignal> signals;
  const OrFlowResult(this.points, this.signals);
}

/// OR Flow visual field: asymmetric multi-layer band around a smoothed spine.
/// The last candle is excluded from confirmed signals because it may be live.
OrFlowResult buildOrFlow(List<Candle> candles) {
  final n = candles.length;
  if (n < 24) return OrFlowResult(List.filled(n, OrFlowPoint.empty), const []);

  final closes = [for (final x in candles) x.close];
  final ranges = atr(candles, 10);
  final spine = ema(closes, 18);
  final velocity = ema([
    for (var i = 0; i < n; i++) i == 0 ? 0.0 : closes[i] - closes[i - 1],
  ], 8);
  final pressure = List<double>.filled(n, double.nan);
  final upper = List<double>.filled(n, double.nan);
  final lower = List<double>.filled(n, double.nan);
  final points = <OrFlowPoint>[];

  for (var i = 0; i < n; i++) {
    final a = ranges[i];
    if (a.isNaN || a <= 0 || spine[i].isNaN || velocity[i].isNaN) {
      points.add(OrFlowPoint.empty);
      continue;
    }
    final p = _tanh(velocity[i] / math.max(a * 0.28, 0.001));
    final width = a * (1.25 + 0.40 * math.min(1.0, p.abs()));
    final up = spine[i] + width * (1 + math.max(p, 0) * 0.85);
    final dn = spine[i] - width * (1 + math.max(-p, 0) * 0.85);
    pressure[i] = p;
    upper[i] = up;
    lower[i] = dn;
    points.add(OrFlowPoint(spine: spine[i], upper: up, lower: dn, pressure: p, atr: a));
  }

  final signals = <OrFlowSignal>[];
  var lastSignal = -20;
  for (var i = 2; i < n - 1; i++) {
    if (points[i] == OrFlowPoint.empty || points[i - 1] == OrFlowPoint.empty) continue;
    final expanding = (upper[i] - lower[i]) > (upper[i - 1] - lower[i - 1]);
    final buy = pressure[i - 1] <= 0.52 && pressure[i] > 0.52 && closes[i] > spine[i] && expanding;
    final sell = pressure[i - 1] >= -0.52 && pressure[i] < -0.52 && closes[i] < spine[i] && expanding;
    if (i - lastSignal < 8) continue;
    if (buy) {
      signals.add(OrFlowSignal(i, 1));
      lastSignal = i;
    } else if (sell) {
      signals.add(OrFlowSignal(i, -1));
      lastSignal = i;
    }
  }
  return OrFlowResult(points, signals);
}
