import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// مدد الفريمات التي يدعمها مؤشر TP.
const tpTimeframeDurations = <String, Duration>{
  '30m': Duration(minutes: 30),
  '1h': Duration(hours: 1),
  '4h': Duration(hours: 4),
  '1d': Duration(days: 1),
};

Duration? tpDurationForTimeframe(String timeframe) =>
    tpTimeframeDurations[timeframe];

/// صفقة TP المرسومة على الشارت. تُحفظ الأسعار كما حُسبت لحظة الإشارة.
class TpTrade {
  final int signalI;
  final int entryI;
  final int bosI;
  final int zoneI;
  final int swingHighI;
  final int swingLowI;
  final int dir;
  final double bosLevel;
  final double zoneTop;
  final double zoneBottom;
  final double bodyTop;
  final double bodyBottom;
  final double entry;
  final double stop;
  final double target4R;
  int exitI;
  String exitReason;

  TpTrade({
    required this.signalI,
    required this.entryI,
    required this.bosI,
    required this.zoneI,
    required this.swingHighI,
    required this.swingLowI,
    required this.dir,
    required this.bosLevel,
    required this.zoneTop,
    required this.zoneBottom,
    required this.bodyTop,
    required this.bodyBottom,
    required this.entry,
    required this.stop,
    required this.target4R,
    this.exitI = -1,
    this.exitReason = '',
  });

  bool get isBuy => dir > 0;
  bool get isOpen => exitI < 0;
}

class TpResult {
  final List<TpTrade> trades;
  const TpResult(this.trades);

  TpTrade? get latest => trades.isEmpty ? null : trades.last;
}

class _TpZone {
  final int bosI;
  final int sourceI;
  final int swingHighI;
  final int swingLowI;
  final int dir;
  final double low;
  final double high;
  final double bodyLow;
  final double bodyHigh;
  final double bosLevel;

  const _TpZone({
    required this.bosI,
    required this.sourceI,
    required this.swingHighI,
    required this.swingLowI,
    required this.dir,
    required this.low,
    required this.high,
    required this.bodyLow,
    required this.bodyHigh,
    required this.bosLevel,
  });
}

class _TpCandidate {
  final int dir;
  final double stop;
  final _TpZone zone;
  const _TpCandidate(this.dir, this.stop, this.zone);
}

/// TP = اتجاه السوق المؤكد (قمم/قيعان 3 شموع) + BOS + إعادة اختبار جسم آخر
/// شمعة معاكسة ضمن آخر خمس شموع قبل الكسر. إشارة الإغلاق تدخل عند افتتاح الشمعة
/// التالية، والوقف وراء طرف المنطقة الكاملة بهامش 0.25 ATR، والهدف ثابت عند 4R.
/// يتجاهل الشمعة غير المكتملة ويتجاهل الإشارات أثناء وجود صفقة مفتوحة.
TpResult buildTp(
  List<Candle> candles, {
  DateTime? nowUtc,
  Duration candleDuration = const Duration(days: 1),
}) {
  const radius = 3;
  const maxZoneAge = 60;
  const maxHold = 365;
  const minRiskAtr = 0.75;
  const stopBufferAtr = 0.25;
  const targetR = 4.0;

  final n = candles.length;
  if (n < 20) return const TpResult(<TpTrade>[]);
  if (candleDuration.inMicroseconds <= 0) {
    throw ArgumentError.value(candleDuration, 'candleDuration');
  }

  final now = (nowUtc ?? DateTime.now()).toUtc();
  var completedEnd = n - 1;
  if (candles.last.time.add(candleDuration).isAfter(now)) {
    completedEnd--;
  }
  if (completedEnd < 1) return const TpResult(<TpTrade>[]);

  final atrValues = atr(candles, 14);
  final highsAt = <int, List<(int, double)>>{};
  final lowsAt = <int, List<(int, double)>>{};
  for (var p = radius; p < n - radius; p++) {
    final high = candles[p].high;
    final low = candles[p].low;
    var isHigh = true;
    var isLow = true;
    for (var j = p - radius; j <= p + radius; j++) {
      if (j == p) continue;
      if (high <= candles[j].high) isHigh = false;
      if (low >= candles[j].low) isLow = false;
      if (!isHigh && !isLow) break;
    }
    if (isHigh) {
      (highsAt[p + radius] ??= <(int, double)>[]).add((p, high));
    }
    if (isLow) {
      (lowsAt[p + radius] ??= <(int, double)>[]).add((p, low));
    }
  }

  final seenHighs = <(int, double)>[];
  final seenLows = <(int, double)>[];
  final trades = <TpTrade>[];
  _TpZone? activeZone;
  TpTrade? activeTrade;

  for (var i = 0; i <= completedEnd; i++) {
    seenHighs.addAll(highsAt[i] ?? const <(int, double)>[]);
    seenLows.addAll(lowsAt[i] ?? const <(int, double)>[]);
    final bar = candles[i];
    final atrNow = atrValues[i];
    if (!atrNow.isFinite || atrNow <= 0) continue;

    // إدارة الصفقة أولاً؛ الوقف يسبق الهدف عند لمس الاثنين داخل شمعة واحدة.
    final openTrade = activeTrade;
    if (openTrade != null && i >= openTrade.entryI) {
      var reason = '';
      if (openTrade.dir > 0 && bar.open <= openTrade.stop ||
          openTrade.dir < 0 && bar.open >= openTrade.stop) {
        reason = 'stop_gap';
      } else if (openTrade.dir > 0 && bar.open >= openTrade.target4R ||
          openTrade.dir < 0 && bar.open <= openTrade.target4R) {
        reason = 'target_gap';
      } else {
        final stopHit = openTrade.dir > 0
            ? bar.low <= openTrade.stop
            : bar.high >= openTrade.stop;
        final targetHit = openTrade.dir > 0
            ? bar.high >= openTrade.target4R
            : bar.low <= openTrade.target4R;
        if (stopHit) {
          reason = 'stop';
        } else if (targetHit) {
          reason = 'target_4R';
        }
      }
      if (reason.isNotEmpty) {
        openTrade
          ..exitI = i
          ..exitReason = reason;
        activeTrade = null;
      } else if (i - openTrade.entryI + 1 >= maxHold) {
        openTrade
          ..exitI = i
          ..exitReason = 'max_hold_exit';
        activeTrade = null;
      }
    }

    // إعادة اختبار جسم المنطقة الفعالة. المنطقة تنتهي بعد 60 شمعة أو بالإبطال.
    _TpCandidate? candidate;
    final zone = activeZone;
    if (zone != null) {
      final age = i - zone.bosI;
      final invalid =
          zone.dir > 0 ? bar.close < zone.low : bar.close > zone.high;
      if (age > maxZoneAge || invalid) {
        activeZone = null;
      } else if (age >= 1) {
        final bullish = bar.close > bar.open;
        final bearish = bar.close < bar.open;
        final rejected = zone.dir > 0
            ? bar.low <= zone.bodyHigh && bar.close > zone.bodyHigh && bullish
            : bar.high >= zone.bodyLow && bar.close < zone.bodyLow && bearish;
        if (rejected) {
          final stop = zone.dir > 0
              ? zone.low - stopBufferAtr * atrNow
              : zone.high + stopBufferAtr * atrNow;
          candidate = _TpCandidate(zone.dir, stop, zone);
          activeZone = null;
        }
      }
    }

    // الاتجاه يتطلب آخر قمتين وقاعين مؤكدين صاعدين أو هابطين.
    var trend = 0;
    if (seenHighs.length >= 2 && seenLows.length >= 2) {
      final h0 = seenHighs[seenHighs.length - 2].$2;
      final h1 = seenHighs.last.$2;
      final l0 = seenLows[seenLows.length - 2].$2;
      final l1 = seenLows.last.$2;
      if (h1 > h0 && l1 > l0) trend = 1;
      if (h1 < h0 && l1 < l0) trend = -1;
    }

    // BOS بإغلاق يتجاوز آخر مستوى مؤكد في اتجاه البنية.
    var bosDir = 0;
    double? bosLevel;
    if (trend > 0 && seenHighs.isNotEmpty) {
      final level = seenHighs.last.$2;
      if (candles[i - 1].close <= level && level < bar.close) {
        bosDir = 1;
        bosLevel = level;
      }
    } else if (trend < 0 && seenLows.isNotEmpty) {
      final level = seenLows.last.$2;
      if (candles[i - 1].close >= level && level > bar.close) {
        bosDir = -1;
        bosLevel = level;
      }
    }

    // بناء منطقة جديدة من آخر شمعة معاكسة ضمن خمس شموع تسبق BOS.
    if (bosDir != 0 && bosLevel != null) {
      Candle? source;
      var sourceI = -1;
      for (var j = i - 1; j >= math.max(0, i - 5); j--) {
        final prior = candles[j];
        final opposite =
            bosDir > 0 ? prior.close < prior.open : prior.close > prior.open;
        if (opposite) {
          source = prior;
          sourceI = j;
          break;
        }
      }
      if (source != null) {
        activeZone = _TpZone(
          bosI: i,
          sourceI: sourceI,
          swingHighI: seenHighs.last.$1,
          swingLowI: seenLows.last.$1,
          dir: bosDir,
          low: source.low,
          high: source.high,
          bodyLow: math.min(source.open, source.close),
          bodyHigh: math.max(source.open, source.close),
          bosLevel: bosLevel,
        );
      }
    }

    // دخول عند افتتاح الشمعة التالية، مع نفس فلاتر المخاطرة المستخدمة بالاختبار.
    if (candidate != null && activeTrade == null && i + 1 < n) {
      final next = candles[i + 1];
      final risk = candidate.dir > 0
          ? next.open - candidate.stop
          : candidate.stop - next.open;
      if (risk > 0 && risk >= minRiskAtr * atrNow) {
        final target = next.open + candidate.dir * targetR * risk;
        if (candidate.dir > 0 || target > 0) {
          final z = candidate.zone;
          final trade = TpTrade(
            signalI: i,
            entryI: i + 1,
            bosI: z.bosI,
            zoneI: z.sourceI,
            swingHighI: z.swingHighI,
            swingLowI: z.swingLowI,
            dir: candidate.dir,
            bosLevel: z.bosLevel,
            zoneTop: z.high,
            zoneBottom: z.low,
            bodyTop: z.bodyHigh,
            bodyBottom: z.bodyLow,
            entry: next.open,
            stop: candidate.stop,
            target4R: target,
          );
          trades.add(trade);
          activeTrade = trade;
        }
      }
    }
  }

  return TpResult(trades);
}
