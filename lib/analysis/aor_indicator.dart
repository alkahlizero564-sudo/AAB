import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// AOR: AAB Order-Block Rejection.
/// Signals are emitted only after a confirmed displacement/BOS, creation of an
/// order block from the last opposite candle, and a first retest rejection.
class AorSignal {
  final int index;
  final int direction; // +1 = buy, -1 = sell
  final int zoneIndex;
  final double entry;
  final double stopLoss;
  final double takeProfit;
  final double zoneTop;
  final double zoneBottom;

  const AorSignal({
    required this.index,
    required this.direction,
    required this.zoneIndex,
    required this.entry,
    required this.stopLoss,
    required this.takeProfit,
    required this.zoneTop,
    required this.zoneBottom,
  });

  bool get isBuy => direction > 0;
}

class _AorZone {
  final int bornIndex;
  final int direction;
  final int sourceIndex;
  final double top;
  final double bottom;
  bool dead = false;

  _AorZone({
    required this.bornIndex,
    required this.direction,
    required this.sourceIndex,
    required this.top,
    required this.bottom,
  });
}

/// Calculates the independent AOR signal series.
///
/// Rules:
/// 1. A displacement candle (body >= [minImpulseAtr] ATR) must close beyond
///    the previous [bosLookback] candle range.
/// 2. The confirming candle must leave a same-direction three-candle FVG whose
///    size is at least [minFvgAtr] ATR.
/// 3. The order block is the most recent opposite-colored candle within
///    [obSearchBars] bars before the displacement.
/// 4. The first later retest consumes the zone. A signal is emitted only if
///    that retest candle closes in the zone's direction and beyond its
///    midpoint.
/// 5. Stop is placed beyond the far side of the zone with an ATR buffer;
///    target defaults to 2R.
///
/// By default the last candle is excluded because market feeds often include
///    an unfinished live candle. Set [includeLastCandle] only for simulations
///    where every supplied candle is known to be closed.
List<AorSignal> aorSignals(
  List<Candle> candles, {
  int bosLookback = 20,
  int obSearchBars = 6,
  int maxZoneAge = 100,
  double minImpulseAtr = 1.2,
  double minFvgAtr = 0.15,
  double rewardRisk = 2.0,
  double stopAtrBuffer = 0.15,
  bool includeLastCandle = false,
}) {
  final n = candles.length;
  final out = <AorSignal>[];
  if (bosLookback < 2 || obSearchBars < 1 || minFvgAtr < 0 || rewardRisk <= 0) {
    return out;
  }
  if (n < math.max(18, bosLookback + 4)) return out;

  final end = includeLastCandle ? n : n - 1;
  if (end <= bosLookback + 2) return out;
  final atrValues = atr(candles, 14);
  final zones = <_AorZone>[];
  final seenSources = <int>{};
  final firstIndex = math.max(16, bosLookback + 2);

  double candleAtr(int i) {
    final value = atrValues[i];
    if (!value.isNaN && value.isFinite && value > 0) return value;
    return math.max(candles[i].high - candles[i].low, 0.0);
  }

  for (var i = firstIndex; i < end; i++) {
    final current = candles[i];
    final atrNow = candleAtr(i);

    // First, check previously formed zones for invalidation or their first
    // retest. A retest without directional rejection consumes the zone too.
    for (final zone in zones) {
      if (zone.dead) continue;
      if (i - zone.bornIndex > maxZoneAge) {
        zone.dead = true;
        continue;
      }
      if (zone.direction > 0
          ? current.close < zone.bottom
          : current.close > zone.top) {
        zone.dead = true;
        continue;
      }

      final touched = current.low <= zone.top && current.high >= zone.bottom;
      if (!touched) continue;
      zone.dead = true;

      final midpoint = (zone.top + zone.bottom) / 2;
      final rejected = zone.direction > 0
          ? current.close > current.open && current.close >= midpoint
          : current.close < current.open && current.close <= midpoint;
      if (!rejected || atrNow <= 0) continue;

      final entry = current.close;
      final stop = zone.direction > 0
          ? zone.bottom - stopAtrBuffer * atrNow
          : zone.top + stopAtrBuffer * atrNow;
      final risk = (entry - stop) * zone.direction;
      if (risk <= 0 || risk > 4 * atrNow) continue;

      out.add(AorSignal(
        index: i,
        direction: zone.direction,
        zoneIndex: zone.sourceIndex,
        entry: entry,
        stopLoss: stop,
        takeProfit: entry + zone.direction * rewardRisk * risk,
        zoneTop: zone.top,
        zoneBottom: zone.bottom,
      ));
    }
    zones.removeWhere((zone) => zone.dead);

    // Confirm the preceding candle as a displacement/BOS after this candle
    // has completed; do not use any future bar.
    final k = i - 1;
    if (k < bosLookback || atrValues[k].isNaN || atrValues[k] <= 0) continue;
    final body = (candles[k].close - candles[k].open).abs();
    if (body < minImpulseAtr * atrValues[k]) continue;

    var previousHigh = -double.infinity;
    var previousLow = double.infinity;
    for (var j = k - bosLookback; j < k; j++) {
      previousHigh = math.max(previousHigh, candles[j].high);
      previousLow = math.min(previousLow, candles[j].low);
    }

    final direction = candles[k].close > candles[k].open &&
            candles[k].close > previousHigh
        ? 1
        : (candles[k].close < candles[k].open && candles[k].close < previousLow
            ? -1
            : 0);
    if (direction == 0) continue;

    // Require a same-direction three-candle FVG created by the confirming
    // candle i. This uses only candles up to i and avoids future leakage.
    final fvgAtr = candleAtr(i);
    final hasBullFvg = candles[i].low > candles[k - 1].high &&
        candles[i].low - candles[k - 1].high >= minFvgAtr * fvgAtr;
    final hasBearFvg = candles[i].high < candles[k - 1].low &&
        candles[k - 1].low - candles[i].high >= minFvgAtr * fvgAtr;
    if ((direction > 0 && !hasBullFvg) || (direction < 0 && !hasBearFvg)) {
      continue;
    }
    // The most recent candle opposing the displacement defines the block.
    for (var j = k - 1; j >= math.max(0, k - obSearchBars); j--) {
      final opposite = direction > 0
          ? candles[j].close < candles[j].open
          : candles[j].close > candles[j].open;
      if (!opposite) continue;
      final sourceKey = j * 2 + (direction > 0 ? 1 : 0);
      if (seenSources.add(sourceKey)) {
        zones.add(_AorZone(
          bornIndex: i,
          direction: direction,
          sourceIndex: j,
          top: candles[j].high,
          bottom: candles[j].low,
        ));
      }
      break;
    }
  }

  return out;
}
