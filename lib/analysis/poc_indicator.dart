import 'dart:math' as math;

import '../models.dart';

const int movingPocLookback = 150;
const int movingPocBins = 30;
const int movingPocSlopeBars = 5;
const int movingPocAtrPeriod = 14;
const double movingPocRetestAtr = 0.25;

class MovingPocSignal {
  final int index;
  final int direction; // +1 buy, -1 sell
  final double poc, atr;

  const MovingPocSignal({
    required this.index,
    required this.direction,
    required this.poc,
    required this.atr,
  });

  bool get isBuy => direction > 0;
}

class MovingPocResult {
  /// Rolling POC aligned with the source candles; the current bar may update it.
  final List<double> poc;

  /// Confirmed signals only; by default the potentially-live last bar is omitted.
  final List<MovingPocSignal> signals;

  const MovingPocResult({required this.poc, required this.signals});
}

/// Returns +1 when price is above POC, -1 when below, and 0 when equal/invalid.
int movingPocPriceSide(double price, double poc) {
  if (!price.isFinite || !poc.isFinite || price == poc) return 0;
  return price > poc ? 1 : -1;
}

/// Builds a rolling volume POC using the historical PO test's rules: the
/// profile uses the latest [lookback] positive-volume candles, and each candle's
/// volume is split evenly over the price bins touched by its high-low range.
MovingPocResult buildMovingPoc(
  List<Candle> candles, {
  int lookback = movingPocLookback,
  int bins = movingPocBins,
  int atrPeriod = movingPocAtrPeriod,
  int slopeBars = movingPocSlopeBars,
  double toleranceAtr = movingPocRetestAtr,
  bool includeLastSignal = false,
}) {
  if (lookback < 2 ||
      bins < 1 ||
      atrPeriod < 1 ||
      slopeBars < 1 ||
      !toleranceAtr.isFinite ||
      toleranceAtr < 0) {
    throw ArgumentError('Invalid moving POC parameters');
  }

  final activeCandles = <Candle>[];
  final activeIndices = <int>[];
  for (var i = 0; i < candles.length; i++) {
    final candle = candles[i];
    if (candle.volume.isFinite &&
        candle.volume > 0 &&
        candle.high.isFinite &&
        candle.low.isFinite &&
        candle.close.isFinite) {
      activeCandles.add(candle);
      activeIndices.add(i);
    }
  }

  final activePoc = _rollingPoc(activeCandles, lookback, bins);
  final atr = _simpleAtr(activeCandles, atrPeriod);
  final poc = List<double>.filled(candles.length, double.nan);
  var activeCursor = 0;
  var latestPoc = double.nan;
  for (var i = 0; i < candles.length; i++) {
    if (activeCursor < activeIndices.length &&
        activeIndices[activeCursor] == i) {
      latestPoc = activePoc[activeCursor];
      activeCursor++;
    }
    poc[i] = latestPoc;
  }

  final signals = <MovingPocSignal>[];
  final firstSignal = math
      .max(lookback, math.max(atrPeriod + 2, slopeBars + 2))
      .toInt();
  for (var i = firstSignal; i < activeCandles.length; i++) {
    final sourceIndex = activeIndices[i];
    if (!includeLastSignal && sourceIndex == candles.length - 1) continue;
    final direction = movingPocSignalDirection(
      activeCandles,
      activePoc,
      atr,
      i,
      slopeBars: slopeBars,
      toleranceAtr: toleranceAtr,
    );
    if (direction == 0 || !atr[i].isFinite || atr[i] <= 0) continue;
    signals.add(
      MovingPocSignal(
        index: sourceIndex,
        direction: direction,
        poc: activePoc[i],
        atr: atr[i],
      ),
    );
  }
  return MovingPocResult(poc: poc, signals: signals);
}

List<double> _rollingPoc(List<Candle> candles, int lookback, int bins) {
  final out = List<double>.filled(candles.length, double.nan);
  for (var i = lookback - 1; i < candles.length; i++) {
    var low = double.infinity;
    var high = -double.infinity;
    final from = i - lookback + 1;
    for (var j = from; j <= i; j++) {
      low = math.min(low, candles[j].low);
      high = math.max(high, candles[j].high);
    }
    if (!low.isFinite || !high.isFinite || high <= low) continue;

    final step = (high - low) / bins;
    final histogram = List<double>.filled(bins, 0);
    for (var j = from; j <= i; j++) {
      final candle = candles[j];
      final firstBin = ((candle.low - low) / step)
          .floor()
          .clamp(0, bins - 1)
          .toInt();
      final lastBin = ((candle.high - low) / step)
          .floor()
          .clamp(0, bins - 1)
          .toInt();
      if (lastBin < firstBin) continue;
      final share = candle.volume / (lastBin - firstBin + 1);
      for (var b = firstBin; b <= lastBin; b++) {
        histogram[b] += share;
      }
    }

    var bestBin = 0;
    for (var b = 1; b < bins; b++) {
      if (histogram[b] > histogram[bestBin]) bestBin = b;
    }
    out[i] = low + step * (bestBin + 0.5);
  }
  return out;
}

/// Returns +1 for buy, -1 for sell, or 0 when the closed-bar setup is absent.
/// [index] is the confirmation bar; the previous bar is the retest bar.
int movingPocSignalDirection(
  List<Candle> candles,
  List<double> poc,
  List<double> atr,
  int index, {
  int slopeBars = movingPocSlopeBars,
  double toleranceAtr = movingPocRetestAtr,
}) {
  if (index <= 1 ||
      index >= candles.length ||
      index >= poc.length ||
      index >= atr.length ||
      slopeBars < 1 ||
      index < slopeBars ||
      !toleranceAtr.isFinite ||
      toleranceAtr < 0) {
    return 0;
  }

  final retestIndex = index - 1;
  final priorIndex = index - 2;
  final slopePoc = poc[index - slopeBars];
  final currentPoc = poc[index];
  final retestPoc = poc[retestIndex];
  final priorPoc = poc[priorIndex];
  final retestAtr = atr[retestIndex];
  if (!slopePoc.isFinite ||
      !currentPoc.isFinite ||
      !retestPoc.isFinite ||
      !priorPoc.isFinite ||
      !retestAtr.isFinite ||
      retestAtr <= 0) {
    return 0;
  }

  final confirmation = candles[index];
  final retest = candles[retestIndex];
  final prior = candles[priorIndex];
  final tolerance = toleranceAtr * retestAtr;
  final touchedPoc =
      retest.low <= retestPoc + tolerance &&
      retest.high >= retestPoc - tolerance;

  final longRetest = touchedPoc && retest.close >= retestPoc - tolerance;
  final shortRetest = touchedPoc && retest.close <= retestPoc + tolerance;
  final isLong =
      currentPoc > slopePoc &&
      prior.close > priorPoc &&
      longRetest &&
      confirmation.close > currentPoc &&
      confirmation.close > retest.high;
  if (isLong) return 1;

  final isShort =
      currentPoc < slopePoc &&
      prior.close < priorPoc &&
      shortRetest &&
      confirmation.close < currentPoc &&
      confirmation.close < retest.low;
  return isShort ? -1 : 0;
}

List<double> _simpleAtr(List<Candle> candles, int period) {
  final n = candles.length;
  final out = List<double>.filled(n, double.nan);
  if (n <= period) return out;

  final trueRanges = List<double>.filled(n, double.nan);
  for (var i = 1; i < n; i++) {
    final candle = candles[i];
    final previousClose = candles[i - 1].close;
    if (!candle.high.isFinite ||
        !candle.low.isFinite ||
        !previousClose.isFinite) {
      continue;
    }
    trueRanges[i] = math.max(
      candle.high - candle.low,
      math.max(
        (candle.high - previousClose).abs(),
        (candle.low - previousClose).abs(),
      ),
    );
  }

  for (var i = period; i < n; i++) {
    var total = 0.0;
    var valid = true;
    for (var j = i - period + 1; j <= i; j++) {
      if (!trueRanges[j].isFinite) {
        valid = false;
        break;
      }
      total += trueRanges[j];
    }
    if (valid) out[i] = total / period;
  }
  return out;
}
