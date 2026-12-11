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
FlResult buildFl(
  List<Candle> candles, {
  int emaPeriod = 9,
  int atrPeriod = 14,
  double minPressure = 0.12,
  int cooldownBars = 8,
}) {
  final n = candles.length;
  final green = List<double>.filled(n, double.nan);
  final red = List<double>.filled(n, double.nan);
  final state = List<int>.filled(n, 0);
  final pressureValues = List<double>.filled(n, double.nan);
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
    pressureValues[i] = pressure;
    green[i] = center[i] + 0.42 * pressure * volatility[i];
    red[i] = center[i] - 0.42 * pressure * volatility[i];
    state[i] = green[i] > red[i] ? 1 : green[i] < red[i] ? -1 : 0;
  }

  // Only accept a cross after the next candle confirms it. The pressure and
  // cooldown filters suppress weak flips and repeated signals in a range.
  var lastSignal = -cooldownBars - 1;
  for (var i = 1; i < n - 1; i++) {
    final direction = state[i];
    if (direction == 0 || state[i - 1] == 0 || direction == state[i - 1]) {
      continue;
    }
    final confirmation = i + 1;
    if (state[confirmation] != direction ||
        pressureValues[i].abs() < minPressure ||
        pressureValues[confirmation].abs() < minPressure ||
        confirmation - lastSignal <= cooldownBars) {
      continue;
    }
    final candle = candles[confirmation];
    final candleAgrees = direction > 0
        ? candle.close > candle.open
        : candle.close < candle.open;
    if (candleAgrees) {
      signals.add(FlSignal(confirmation, direction));
      lastSignal = confirmation;
    }
  }

  // Keep invalid leading values explicit for safe chart bounds.
  for (var i = 0; i < n; i++) {
    if (!green[i].isFinite) green[i] = double.nan;
    if (!red[i].isFinite) red[i] = double.nan;
  }
  return FlResult(green: green, red: red, state: state, signals: signals);
}
