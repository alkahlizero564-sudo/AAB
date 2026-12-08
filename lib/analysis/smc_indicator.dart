import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

class SmcZone {
  final int startI;
  final int sweepI;
  final int bosI;
  final int dir; // +1 demand / -1 supply
  final double sweepLevel;
  final double top;
  final double bottom;
  final double fvgTop;
  final double fvgBottom;
  bool used = false;

  SmcZone({
    required this.startI,
    required this.sweepI,
    required this.bosI,
    required this.dir,
    required this.sweepLevel,
    required this.top,
    required this.bottom,
    required this.fvgTop,
    required this.fvgBottom,
  });

  double get overlapTop => math.min(top, fvgTop);
  double get overlapBottom => math.max(bottom, fvgBottom);
  bool get hasOverlap => overlapTop > overlapBottom;
  bool contains(double low, double high) =>
      low <= overlapTop && high >= overlapBottom;
}

class SmcSignal {
  final int i;
  final int dir;
  final int zoneStartI;
  final int sweepI;
  final int bosI;
  final double entry;
  final double stop;
  final double tp1;
  final double tp2;
  final double atr;
  final List<String> reasons;

  const SmcSignal({
    required this.i,
    required this.dir,
    required this.zoneStartI,
    required this.sweepI,
    required this.bosI,
    required this.entry,
    required this.stop,
    required this.tp1,
    required this.tp2,
    required this.atr,
    required this.reasons,
  });
}

class SmcResult {
  final List<SmcZone> zones;
  final List<SmcSignal> signals;
  final List<int> liquiditySweeps;
  final List<int> bos;

  const SmcResult(this.zones, this.signals, this.liquiditySweeps, this.bos);
}

/// SMC sequence: liquidity sweep -> BOS -> order block + FVG -> retest.
/// Only completed candles are considered; the last candle is excluded.
SmcResult buildSmc(List<Candle> candles) {
  const swing = 3;
  const atrLen = 14;
  const fvgMinAtr = 0.1;
  const zoneLife = 80;
  const stopAtrBuffer = 0.15;
  const target1R = 1.1;
  const target2R = 2.5;

  final n = candles.length;
  if (n < 2 * swing + atrLen + 5) {
    return const SmcResult([], [], [], []);
  }
  final ranges = atr(candles, atrLen);
  final zones = <SmcZone>[];
  final signals = <SmcSignal>[];
  final sweeps = <int>[];
  final bosMarks = <int>[];
  var lastHigh = double.nan;
  var lastLow = double.nan;
  var lastHighI = -1;
  var lastLowI = -1;
  var pendingSweepDir = 0;
  var pendingSweepI = -1;
  var pendingSweepLevel = double.nan;
  var active = false;
  final end = n - 2;

  bool isSwingHigh(int i) {
    for (var j = i - swing; j <= i + swing; j++) {
      if (j != i && candles[j].high >= candles[i].high) return false;
    }
    return true;
  }

  bool isSwingLow(int i) {
    for (var j = i - swing; j <= i + swing; j++) {
      if (j != i && candles[j].low <= candles[i].low) return false;
    }
    return true;
  }

  for (var i = 2 * swing; i <= end; i++) {
    final pivot = i - swing;
    if (isSwingHigh(pivot)) {
      lastHigh = candles[pivot].high;
      lastHighI = pivot;
    }
    if (isSwingLow(pivot)) {
      lastLow = candles[pivot].low;
      lastLowI = pivot;
    }
    final a = ranges[i];
    if (a.isNaN || a <= 0) continue;

    final sweepUp = lastHighI >= 0 && candles[i].high > lastHigh &&
        candles[i].close < lastHigh;
    final sweepDown = lastLowI >= 0 && candles[i].low < lastLow &&
        candles[i].close > lastLow;
    if (sweepUp) {
      pendingSweepDir = -1;
      pendingSweepI = i;
      pendingSweepLevel = lastHigh;
      sweeps.add(i);
    } else if (sweepDown) {
      pendingSweepDir = 1;
      pendingSweepI = i;
      pendingSweepLevel = lastLow;
      sweeps.add(i);
    }

    final bullishBos = pendingSweepDir == 1 && lastHighI >= 0 && lastHighI < pendingSweepI &&
        candles[i].close > lastHigh;
    final bearishBos = pendingSweepDir == -1 && lastLowI >= 0 && lastLowI < pendingSweepI &&
        candles[i].close < lastLow;
    if (bullishBos || bearishBos) {
      final dir = bullishBos ? 1 : -1;
      final obStart = _findOrderBlock(candles, i, dir);
      final fvg = _findFvg(candles, i, dir, a, fvgMinAtr);
      if (obStart >= 0 && fvg != null) {
        final ob = candles[obStart];
        final obTop = dir > 0 ? math.max(ob.open, ob.close) : ob.high;
        final obBottom = dir > 0 ? ob.low : math.min(ob.open, ob.close);
        zones.add(SmcZone(
          startI: obStart,
          sweepI: pendingSweepI,
          bosI: i,
          dir: dir,
          sweepLevel: pendingSweepLevel,
          top: obTop,
          bottom: obBottom,
          fvgTop: fvg[0],
          fvgBottom: fvg[1],
        ));
        bosMarks.add(i);
      }
      pendingSweepDir = 0;
      pendingSweepI = -1;
      pendingSweepLevel = double.nan;
    }

    zones.removeWhere((z) => i - z.bosI > zoneLife ||
        (z.dir > 0 && candles[i].close < z.bottom) ||
        (z.dir < 0 && candles[i].close > z.top));

    if (active) {
      // A new signal is allowed only after the previous setup is no longer active.
      // This keeps the output one-trade-at-a-time without inventing fills.
      active = false;
    }
    if (active || zones.isEmpty) continue;
    for (final zone in zones.reversed) {
      if (zone.used || zone.bosI >= i || i - zone.bosI < 1 || !zone.hasOverlap) {
        continue;
      }
      if (!zone.contains(candles[i].low, candles[i].high)) continue;
      final confirm = zone.dir > 0
          ? candles[i].close > candles[i].open && candles[i].close > candles[i - 1].high
          : candles[i].close < candles[i].open && candles[i].close < candles[i - 1].low;
      if (!confirm) continue;
      final rawStop = zone.dir > 0
          ? math.min(zone.bottom, zone.sweepLevel) - a * stopAtrBuffer
          : math.max(zone.top, zone.sweepLevel) + a * stopAtrBuffer;
      final entry = candles[i].close;
      final risk = (entry - rawStop).abs();
      if (risk <= 0 || risk > a * 6) continue;
      signals.add(SmcSignal(
        i: i,
        dir: zone.dir,
        zoneStartI: zone.startI,
        sweepI: zone.sweepI,
        bosI: zone.bosI,
        entry: entry,
        stop: rawStop,
        tp1: entry + zone.dir * risk * target1R,
        tp2: entry + zone.dir * risk * target2R,
        atr: a,
        reasons: [
          'liquidity sweep',
          'break of structure',
          'order block retest',
          'fair value gap',
          'confirmation candle',
        ],
      ));
      zone.used = true;
      active = true;
      break;
    }
  }
  return SmcResult(zones, signals, sweeps, bosMarks);
}

int _findOrderBlock(List<Candle> candles, int impulse, int dir) {
  final start = math.max(0, impulse - 6);
  for (var i = impulse - 1; i >= start; i--) {
    final bullish = candles[i].close > candles[i].open;
    final bearish = candles[i].close < candles[i].open;
    if ((dir > 0 && bearish) || (dir < 0 && bullish)) return i;
  }
  return -1;
}

List<double>? _findFvg(List<Candle> candles, int impulse, int dir, double a, double minAtr) {
  if (impulse < 2) return null;
  final left = candles[impulse - 2];
  final right = candles[impulse];
  if (dir > 0 && right.low - left.high >= a * minAtr) {
    return [right.low, left.high];
  }
  if (dir < 0 && left.low - right.high >= a * minAtr) {
    return [left.low, right.high];
  }
  return null;
}
