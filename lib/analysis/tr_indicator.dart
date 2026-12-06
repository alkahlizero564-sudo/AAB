import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';
import 'smc.dart' show pivotHighs, pivotLows;

/// صفقة TR مكتملة أو مفتوحة. كل الأسعار نظرية على إغلاق شمعة التأكيد.
class TRTrade {
  final int i;
  final int dir;
  final int bosI;
  final double entry;
  final double initialStop;
  final double tp1;
  final double tp2;
  final double tp3;
  int exitI;
  String exitReason;

  TRTrade({
    required this.i,
    required this.dir,
    required this.bosI,
    required this.entry,
    required this.initialStop,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    this.exitI = -1,
    this.exitReason = '',
  });
}

/// إعداد TR المعلّق بعد BOS، قبل أن يعود السعر إلى منتصف FVG.
class TRSetup {
  final int bosI;
  final int dir;
  final double top;
  final double bottom;
  final double protectedLevel;
  final int zoneTs;

  const TRSetup(this.bosI, this.dir, this.top, this.bottom,
      this.protectedLevel, this.zoneTs);

  Zone get zone => Zone('FVG', dir, top, bottom, zoneTs, dir > 0 ? 'TR FVG ▲' : 'TR FVG ▼');
}

class TRResult {
  final List<TRTrade> trades;
  final List<TRSetup> setups;
  final List<ChartMark> marks;

  const TRResult(this.trades, this.setups, this.marks);

  TRTrade? get latestTrade => trades.isEmpty ? null : trades.last;
  TRSetup? get latestSetup => setups.isEmpty ? null : setups.last;
}

/// TR = Trend/Retest:
/// 1) swing مؤكد (3 شموع يميناً ويساراً)؛ 2) BOS بإغلاق؛
/// 3) FVG على شمعة BOS؛ 4) دخول من منتصف FVG عند إعادة الاختبار؛
/// 5) وقف خلف Protected High/Low؛ والأهداف 1R/2R/3R.
///
/// الحلقة لا تستخدم pivot قبل لحظة تأكيده، ولا تستخدم الشمعة الحية الأخيرة.
TRResult buildTR(List<Candle> c) {
  const left = 3, right = 3;
  final n = c.length;
  if (n < 20) return const TRResult(<TRTrade>[], <TRSetup>[], <ChartMark>[]);

  final at = atr(c, 14);
  final highs = {for (final p in pivotHighs(c, left, right)) p.i + right: p};
  final lows = {for (final p in pivotLows(c, left, right)) p.i + right: p};
  final trades = <TRTrade>[];
  final setups = <TRSetup>[];
  final marks = <ChartMark>[];
  double? swingHigh, swingLow;
  TRSetup? pending;
  TRTrade? active;
  final completedEnd = n - 2;

  void closeTrade(TRTrade t, int i, String reason) {
    t.exitI = i;
    t.exitReason = reason;
    active = null;
  }

  for (var i = 1; i <= completedEnd; i++) {
    // لا يصبح swing متاحاً إلا بعد مرور right شموع يمينه.
    final ph = highs[i];
    if (ph != null) swingHigh = ph.p;
    final pl = lows[i];
    if (pl != null) swingLow = pl.p;

    if (active != null) {
      final t = active!;
      if (t.dir > 0) {
        if (c[i].low <= t.initialStop) {
          closeTrade(t, i, 'وقف');
        } else if (c[i].high >= t.tp3) {
          closeTrade(t, i, 'TP3');
        }
      } else {
        if (c[i].high >= t.initialStop) {
          closeTrade(t, i, 'وقف');
        } else if (c[i].low <= t.tp3) {
          closeTrade(t, i, 'TP3');
        }
      }
    }

    // إعادة الاختبار لا تُقبل على شمعة BOS نفسها.
    final p = pending;
    if (p != null && active == null && i > p.bosI) {
      final touched = p.dir > 0
          ? c[i].low <= p.top && c[i].high >= p.bottom && c[i].close >= p.bottom
          : c[i].high >= p.bottom && c[i].low <= p.top && c[i].close <= p.top;
      if (touched) {
        final entry = (p.top + p.bottom) / 2;
        final rawRisk = p.dir > 0 ? entry - p.protectedLevel : p.protectedLevel - entry;
        final buffer = (at[i].isFinite ? at[i] : c[i].high - c[i].low) * 0.05;
        final risk = rawRisk + buffer;
        if (risk > 0 && risk.isFinite) {
          final stop = p.dir > 0 ? p.protectedLevel - buffer : p.protectedLevel + buffer;
          final t = TRTrade(
            i: i,
            dir: p.dir,
            bosI: p.bosI,
            entry: entry,
            initialStop: stop,
            tp1: entry + p.dir * risk,
            tp2: entry + p.dir * risk * 2,
            tp3: entry + p.dir * risk * 3,
          );
          trades.add(t);
          active = t;
          marks.add(ChartMark(c[i].ts, p.dir, p.dir > 0 ? 'TR BUY' : 'TR SELL'));
        }
        pending = null;
      } else if (p.dir > 0 ? c[i].close < p.bottom : c[i].close > p.top) {
        // إبطال FVG قبل إعادة الاختبار الصحيحة.
        pending = null;
      }
    }

    // BOS بإغلاق فوق/تحت آخر swing مؤكد، وFVG على نفس شمعة BOS.
    final a = at[i].isFinite ? at[i] : c[i].high - c[i].low;
    final minGap = math.max(0.0, 0.15 * a);
    if (pending == null && active == null && i >= 2) {
      if (swingHigh != null && c[i - 1].close <= swingHigh! && c[i].close > swingHigh! &&
          c[i].low > c[i - 2].high && c[i].low - c[i - 2].high >= minGap && swingLow != null && swingLow! < c[i].close) {
        pending = TRSetup(i, 1, c[i].low, c[i - 2].high, swingLow!, c[i - 1].ts);
        setups.add(pending!);
        marks.add(ChartMark(c[i].ts, 1, 'TR BOS ▲'));
      } else if (swingLow != null && c[i - 1].close >= swingLow! && c[i].close < swingLow! &&
          c[i].high < c[i - 2].low && c[i - 2].low - c[i].high >= minGap && swingHigh != null && swingHigh! > c[i].close) {
        pending = TRSetup(i, -1, c[i - 2].low, c[i].high, swingHigh!, c[i - 1].ts);
        setups.add(pending!);
        marks.add(ChartMark(c[i].ts, -1, 'TR BOS ▼'));
      }
    }
  }
  return TRResult(trades, setups, marks);
}
