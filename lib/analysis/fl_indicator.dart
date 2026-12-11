import '../models.dart';
import 'indicators.dart';

class FlSignal {
  final int index;
  final int direction; // +1 = BUY, -1 = SELL
  const FlSignal(this.index, this.direction);

  bool get isBuy => direction > 0;
}

class FlResult {
  final List<double> green;
  final List<double> red;
  final List<int> state;
  final List<FlSignal> signals;

  const FlResult({
    required this.green,
    required this.red,
    required this.state,
    required this.signals,
  });

  FlSignal? get latest => signals.isEmpty ? null : signals.last;
}

/// FL: two-line flow crossover.
///
/// The green line represents buying pressure and the red line selling pressure.
/// A confirmed close where green moves above red emits BUY; the inverse emits
/// SELL. The calculation uses only the current and previous closed candles.
FlResult buildFl(List<Candle> candles, {int emaPeriod = 9, int atrPeriod = 14}) {
  final n = candles.length;
  final green = List<double>.filled(n, double.nan);
  final red = List<double>.filled(n, double.nan);
  final state = List<int>.filled(n, 0);
  final signals = <FlSignal>[];
  if (n == 0) {
    return FlResult(green: green, red: red, state: state, signals: signals);
  }

  final closes = candles.map((c) => c.close).toList();
  final center = ema(closes, emaPeriod);
  final volatility = atr(candles, atrPeriod);

  for (var i = 1; i < n; i++) {
    if (center[i].isNaN || center[i - 1].isNaN || volatility[i].isNaN ||
        !volatility[i].isFinite || volatility[i] <= 0) {
      continue;
    }
    final pressure = ((center[i] - center[i - 1]) / volatility[i])
        .clamp(-1.0, 1.0)
        .toDouble();
    green[i] = center[i] + 0.42 * pressure * volatility[i];
    red[i] = center[i] - 0.42 * pressure * volatility[i];
    state[i] = green[i] > red[i] ? 1 : green[i] < red[i] ? -1 : 0;
    if (state[i] != 0 && state[i - 1] != 0 && state[i] != state[i - 1]) {
      signals.add(FlSignal(i, state[i]));
    }
  }

  // Keep invalid leading values explicit for safe chart bounds.
  for (var i = 0; i < n; i++) {
    if (!green[i].isFinite) green[i] = double.nan;
    if (!red[i].isFinite) red[i] = double.nan;
  }
  return FlResult(green: green, red: red, state: state, signals: signals);
}
