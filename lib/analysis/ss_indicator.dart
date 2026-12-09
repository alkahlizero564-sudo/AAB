import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

enum SsLineType { equalHighs, equalLows, fallingHighs, risingLows }

class SsLine {
  final SsLineType type;
  final int firstIndex;
  final int secondIndex;
  final double firstPrice;
  final double secondPrice;
  final int endIndex;
  final double? intersectionIndex;

  const SsLine({
    required this.type,
    required this.firstIndex,
    required this.secondIndex,
    required this.firstPrice,
    required this.secondPrice,
    required this.endIndex,
    this.intersectionIndex,
  });

  bool get isHorizontal =>
      type == SsLineType.equalHighs || type == SsLineType.equalLows;

  double priceAt(double index) {
    if (isHorizontal || secondIndex == firstIndex) return secondPrice;
    return firstPrice +
        (secondPrice - firstPrice) *
            (index - firstIndex) /
            (secondIndex - firstIndex);
  }

  String get label => switch (type) {
        SsLineType.equalHighs => 'قمم متساوية',
        SsLineType.equalLows => 'قيعان متساوية',
        SsLineType.fallingHighs => 'مقاومة هابطة',
        SsLineType.risingLows => 'دعم صاعد',
      };
}

class SsSignal {
  final int index;
  final int direction; // +1 شراء، -1 بيع
  final SsLineType brokenLine;
  final double level;

  const SsSignal({
    required this.index,
    required this.direction,
    required this.brokenLine,
    required this.level,
  });
}

class SsResult {
  final List<SsLine> lines;
  final List<SsSignal> signals;
  final List<double> atrValues;

  const SsResult({
    required this.lines,
    required this.signals,
    required this.atrValues,
  });
}

class _Swing {
  final int index;
  final double price;
  const _Swing(this.index, this.price);
}

class _Pool {
  final int side; // +1 قمم متساوية، -1 قيعان متساوية
  final int firstIndex;
  int lastIndex;
  double price;
  int touches;
  int brokenIndex = -1;

  _Pool(this.side, this.firstIndex, this.lastIndex, this.price) : touches = 1;

  bool get active => brokenIndex < 0;
}

/// SS يرسم تجمعات القمم/القيعان المتقاربة وخطوط القمم الهابطة والقيعان الصاعدة.
/// النقاط المحورية لا تُستخدم إلا بعد تأكيدها بثلاث شموع لاحقة. الإشارة لا تظهر
/// إلا عند إغلاق شمعة عابرة للمستوى بهامش ATR، وعلى شمعة في اتجاه الاختراق.
SsResult buildSs(
  List<Candle> candles, {
  int pivotLeft = 3,
  int pivotRight = 3,
  int atrPeriod = 14,
  double equalToleranceAtr = 0.18,
  double breakoutBufferAtr = 0.05,
  int cooldownBars = 6,
  int maxLineAge = 400,
}) {
  final n = candles.length;
  if (n == 0) {
    return const SsResult(lines: [], signals: [], atrValues: []);
  }
  final atrValues = atr(candles, atrPeriod);
  final highs = <_Swing>[];
  final lows = <_Swing>[];
  final pools = <_Pool>[];
  final signals = <SsSignal>[];
  SsLine? fallingHighs;
  SsLine? risingLows;
  var lastSignalIndex = -cooldownBars - 1;

  void addPool(int side, _Swing swing) {
    final a = atrValues[swing.index];
    if (!a.isFinite || a <= 0) return;
    final tolerance = math.max(a * equalToleranceAtr, swing.price.abs() * 1e-8);
    _Pool? match;
    for (final pool in pools.reversed) {
      if (!pool.active ||
          pool.side != side ||
          swing.index - pool.lastIndex > maxLineAge) {
        continue;
      }
      if ((pool.price - swing.price).abs() <= tolerance) {
        match = pool;
        break;
      }
    }
    if (match == null) {
      pools.add(_Pool(side, swing.index, swing.index, swing.price));
    } else {
      match.price =
          (match.price * match.touches + swing.price) / (match.touches + 1);
      match.touches++;
      match.lastIndex = swing.index;
    }
  }

  // Rising support converges with equal highs; falling resistance converges
  // with equal lows. Return the projected candle index where they meet.
  double? contactIndex(_Pool pool) {
    if (pool.touches < 2) return null;
    final diagonal = pool.side > 0 ? risingLows : fallingHighs;
    if (diagonal == null) return null;
    final slope = (diagonal.secondPrice - diagonal.firstPrice) /
        (diagonal.secondIndex - diagonal.firstIndex);
    if (!slope.isFinite || slope.abs() < 1e-12) return null;
    final x = diagonal.firstIndex + (pool.price - diagonal.firstPrice) / slope;
    if (!x.isFinite ||
        x < diagonal.secondIndex ||
        x - diagonal.secondIndex > maxLineAge) {
      return null;
    }
    return x;
  }

  for (var i = 0; i < n - 1; i++) {
    // Pivot p is confirmed only when the right-hand candles have closed.
    final p = i - pivotRight;
    if (p >= pivotLeft && p + pivotRight < n) {
      var isHigh = true;
      var isLow = true;
      for (var j = p - pivotLeft; j <= p + pivotRight; j++) {
        if (j == p) continue;
        if (candles[j].high >= candles[p].high) isHigh = false;
        if (candles[j].low <= candles[p].low) isLow = false;
      }
      if (isHigh) {
        final swing = _Swing(p, candles[p].high);
        highs.add(swing);
        if (highs.length > 12) highs.removeAt(0);
        addPool(1, swing);
        if (highs.length >= 2) {
          final a = highs[highs.length - 2];
          final b = highs.last;
          if (b.price < a.price && b.index > a.index) {
            fallingHighs = SsLine(
              type: SsLineType.fallingHighs,
              firstIndex: a.index,
              secondIndex: b.index,
              firstPrice: a.price,
              secondPrice: b.price,
              endIndex: n - 2,
            );
          }
        }
      }
      if (isLow) {
        final swing = _Swing(p, candles[p].low);
        lows.add(swing);
        if (lows.length > 12) lows.removeAt(0);
        addPool(-1, swing);
        if (lows.length >= 2) {
          final a = lows[lows.length - 2];
          final b = lows.last;
          if (b.price > a.price && b.index > a.index) {
            risingLows = SsLine(
              type: SsLineType.risingLows,
              firstIndex: a.index,
              secondIndex: b.index,
              firstPrice: a.price,
              secondPrice: b.price,
              endIndex: n - 2,
            );
          }
        }
      }
    }

    if (i == 0 || !atrValues[i].isFinite || atrValues[i] <= 0) continue;
    final priorClose = candles[i - 1].close;
    final close = candles[i].close;
    final buffer = atrValues[i] * breakoutBufferAtr;
    final upHits = <(SsLineType, double)>[];
    final downHits = <(SsLineType, double)>[];

    for (final pool in pools) {
      if (!pool.active || pool.touches < 2 || i - pool.lastIndex > maxLineAge) {
        continue;
      }
      final contact = contactIndex(pool);
      if (contact == null || i + 1e-9 < contact) continue;
      final line = pool.side > 0 ? SsLineType.equalHighs : SsLineType.equalLows;
      final level = pool.price;
      if (pool.side > 0 && priorClose <= level && close > level + buffer) {
        upHits.add((line, level));
      } else if (pool.side < 0 &&
          priorClose >= level &&
          close < level - buffer) {
        downHits.add((line, level));
      }
    }

    for (final line in [fallingHighs, risingLows]) {
      if (line == null ||
          i < line.secondIndex ||
          i - line.secondIndex > maxLineAge) {
        continue;
      }
      final priorLevel = line.priceAt(i - 1.0);
      final currentLevel = line.priceAt(i.toDouble());
      if (line.type == SsLineType.fallingHighs &&
          priorClose <= priorLevel &&
          close > currentLevel + buffer) {
        upHits.add((line.type, currentLevel));
      } else if (line.type == SsLineType.risingLows &&
          priorClose >= priorLevel &&
          close < currentLevel - buffer) {
        downHits.add((line.type, currentLevel));
      }
    }

    // Only a directional closing candle confirms a breakout.
    final bullish = close > candles[i].open;
    final bearish = close < candles[i].open;
    final buy = upHits.isNotEmpty && bullish && downHits.isEmpty;
    final sell = downHits.isNotEmpty && bearish && upHits.isEmpty;
    if (i - lastSignalIndex < cooldownBars || (!buy && !sell)) continue;

    final chosen = buy ? upHits.first : downHits.first;
    signals.add(SsSignal(
      index: i,
      direction: buy ? 1 : -1,
      brokenLine: chosen.$1,
      level: chosen.$2,
    ));
    lastSignalIndex = i;

    // A breached horizontal pool is no longer an active level.
    for (final pool in pools) {
      if (pool.side > 0 && buy && (pool.price - chosen.$2).abs() <= buffer) {
        pool.brokenIndex = i;
      } else if (pool.side < 0 &&
          sell &&
          (pool.price - chosen.$2).abs() <= buffer) {
        pool.brokenIndex = i;
      }
    }
  }

  final end = math.max(0, n - 2).toInt();
  final displayLines = <SsLine>[];
  for (final pool in pools) {
    if (pool.touches < 2 || end - pool.lastIndex > maxLineAge) continue;
    final lineEnd = pool.brokenIndex >= 0 ? pool.brokenIndex : end;
    displayLines.add(SsLine(
      type: pool.side > 0 ? SsLineType.equalHighs : SsLineType.equalLows,
      firstIndex: pool.firstIndex,
      secondIndex: pool.lastIndex,
      firstPrice: pool.price,
      secondPrice: pool.price,
      endIndex: lineEnd,
    ));
  }
  for (final diagonal in [fallingHighs, risingLows]) {
    if (diagonal == null) continue;
    _Pool? nearestPool;
    double? nearestContact;
    final oppositeSide = diagonal.type == SsLineType.risingLows ? 1 : -1;
    for (final pool in pools) {
      if (pool.side != oppositeSide || pool.touches < 2) continue;
      final contact = contactIndex(pool);
      if (contact == null ||
          (pool.brokenIndex >= 0 && contact > pool.brokenIndex)) {
        continue;
      }
      if (nearestContact == null || contact < nearestContact) {
        nearestPool = pool;
        nearestContact = contact;
      }
    }
    if (nearestPool == null || nearestContact == null) {
      displayLines.add(diagonal);
      continue;
    }
    final endAt = nearestContact.ceil();
    displayLines.add(SsLine(
      type: diagonal.type,
      firstIndex: diagonal.firstIndex,
      secondIndex: diagonal.secondIndex,
      firstPrice: diagonal.firstPrice,
      secondPrice: diagonal.secondPrice,
      endIndex: endAt,
      intersectionIndex: nearestContact,
    ));
    final horizontalIndex = displayLines.indexWhere((line) =>
        line.isHorizontal &&
        line.firstIndex == nearestPool!.firstIndex &&
        line.secondIndex == nearestPool!.lastIndex);
    if (horizontalIndex >= 0) {
      final horizontal = displayLines[horizontalIndex];
      displayLines[horizontalIndex] = SsLine(
        type: horizontal.type,
        firstIndex: horizontal.firstIndex,
        secondIndex: horizontal.secondIndex,
        firstPrice: horizontal.firstPrice,
        secondPrice: horizontal.secondPrice,
        endIndex: math.max(horizontal.endIndex, endAt),
      );
    }
  }

  return SsResult(lines: displayLines, signals: signals, atrValues: atrValues);
}
