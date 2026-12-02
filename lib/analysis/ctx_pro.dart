import 'dart:math' as math;
import '../models.dart';
import 'indicators.dart';

/// إشارة Context Pro. dir: 1 شراء، -1 بيع
class CtxSignal {
  final int i, dir;
  final String kind;
  final double entry, sl, tp, level;
  const CtxSignal(
      this.i, this.dir, this.kind, this.entry, this.sl, this.tp, this.level);
}

class _Lvl {
  final double p;
  final bool isRes;
  final int born;
  int state = 0; // 0 نشط، 1 مكسور (ننتظر إعادة اختبار)
  int brokenAt = -1;
  int dir = 0; // اتجاه الكسر
  int cool = -100;
  bool dead = false;
  _Lvl(this.p, this.isRes, this.born);
}

int _trendAt(List<Candle> c, List<double> e50, List<double> e200, int i) {
  if (e50[i].isNaN || e200[i].isNaN) return 0;
  final p = c[i].close;
  if (p > e50[i] && e50[i] > e200[i]) return 1;
  if (p < e50[i] && e50[i] < e200[i]) return -1;
  return 0;
}

List<CtxSignal> ctxSignals(
  List<Candle> c, {
  int left = 5,
  int right = 3,
  double rr = 2.0,
  bool useTrend = true,
  int maxAge = 300,
}) {
  final n = c.length;
  final out = <CtxSignal>[];
  if (n < 260) return out;
  final at = atr(c, 14);
  final cl = [for (final k in c) k.close];
  final e50 = ema(cl, 50);
  final e200 = ema(cl, 200);
  final lv = <_Lvl>[];
  final last = <int, int>{1: -100, -1: -100};

  for (var i = left + right + 1; i < n; i++) {
    final a = (at[i].isNaN || at[i] <= 0) ? (c[i].high - c[i].low) : at[i];
    if (a <= 0) continue;
    final tol = 0.3 * a;
    final k = c[i];
    final tr = _trendAt(c, e50, e200, i);

    // 1) مستويات جديدة (قمة/قاع تأكدت الآن)
    final p = i - right;
    if (p - left >= 0) {
      var isH = true, isL = true;
      for (var j = p - left; j <= p + right; j++) {
        if (j == p) continue;
        if (c[j].high > c[p].high) isH = false;
        if (c[j].low < c[p].low) isL = false;
      }
      if (isH &&
          c[p].high > k.close &&
          !lv.any((z) => !z.dead && (z.p - c[p].high).abs() < 0.5 * a)) {
        lv.add(_Lvl(c[p].high, true, i));
      }
      if (isL &&
          c[p].low < k.close &&
          !lv.any((z) => !z.dead && (z.p - c[p].low).abs() < 0.5 * a)) {
        lv.add(_Lvl(c[p].low, false, i));
      }
    }

    void add(int dir, String kind, double lvl) {
      if (i - last[dir]! < 5) return;
      final entry = k.close;
      final sl = dir > 0
          ? math.min(k.low, lvl) - 0.3 * a
          : math.max(k.high, lvl) + 0.3 * a;
      final risk = (entry - sl) * dir;
      if (risk <= 0 || risk > 3 * a) return;
      out.add(CtxSignal(i, dir, kind, entry, sl, entry + dir * rr * risk, lvl));
      last[dir] = i;
    }

    // 2) فحص المستويات
    final body = (k.close - k.open).abs();
    for (final z in lv) {
      if (z.dead) continue;
      if (i - z.born > maxAge) {
        z.dead = true;
        continue;
      }
      if (z.state == 0) {
        if (z.isRes) {
          if (k.close > z.p + 0.2 * a && body >= 0.5 * a) {
            z.state = 1;
            z.brokenAt = i;
            z.dir = 1;
          } else if (i - z.cool >= 10 &&
              k.high >= z.p - tol &&
              k.close < z.p &&
              k.close < k.open &&
              (!useTrend || tr <= 0)) {
            z.cool = i;
            add(-1, 'ارتداد من مقاومة', z.p);
          }
        } else {
          if (k.close < z.p - 0.2 * a && body >= 0.5 * a) {
            z.state = 1;
            z.brokenAt = i;
            z.dir = -1;
          } else if (i - z.cool >= 10 &&
              k.low <= z.p + tol &&
              k.close > z.p &&
              k.close > k.open &&
              (!useTrend || tr >= 0)) {
            z.cool = i;
            add(1, 'ارتداد من دعم', z.p);
          }
        }
      } else {
        final d = i - z.brokenAt;
        if (d > 25) {
          z.dead = true;
          continue;
        }
        if (z.dir > 0) {
          if (k.close < z.p - 0.5 * a) {
            z.dead = true;
          } else if (d >= 2 &&
              k.low <= z.p + tol &&
              k.close > z.p &&
              k.close > k.open &&
              (!useTrend || tr >= 0)) {
            z.dead = true;
            add(1, 'إعادة اختبار بعد اختراق', z.p);
          }
        } else {
          if (k.close > z.p + 0.5 * a) {
            z.dead = true;
          } else if (d >= 2 &&
              k.high >= z.p - tol &&
              k.close < z.p &&
              k.close < k.open &&
              (!useTrend || tr <= 0)) {
            z.dead = true;
            add(-1, 'إعادة اختبار بعد كسر', z.p);
          }
        }
      }
    }
    lv.removeWhere((z) => z.dead);
  }
  return out;
}

/// يحسب الأرباح/الصفقات المغلقة (الوقف أو الهدف أيهما أولاً).
({int total, int wins}) ctxEval(List<Candle> c, List<CtxSignal> sigs) {
  var total = 0, wins = 0;
  for (final s in sigs) {
    for (var j = s.i + 1; j < c.length; j++) {
      final hitSl = s.dir > 0 ? c[j].low <= s.sl : c[j].high >= s.sl;
      final hitTp = s.dir > 0 ? c[j].high >= s.tp : c[j].low <= s.tp;
      if (hitSl) {
        total++;
        break;
      }
      if (hitTp) {
        total++;
        wins++;
        break;
      }
    }
  }
  return (total: total, wins: wins);
}

/// جدول اختبار بعدة إعدادات.
String ctxSweep(List<Candle> c) {
  final buf = StringBuffer();
  for (final right in const [3, 5]) {
    for (final rr in const [1.5, 2.0]) {
      for (final tf in const [true, false]) {
        final sigs = ctxSignals(c, right: right, rr: rr, useTrend: tf);
        final r = ctxEval(c, sigs);
        final rate = r.total == 0 ? 0.0 : r.wins * 100 / r.total;
        final be = 100 / (1 + rr);
        final bounce = sigs.where((s) => s.kind.startsWith('ارتداد')).length;
        buf.writeln('قمة$right | RR$rr | ${tf ? "مع الاتجاه" : "بدون فلتر"}\n'
            '   ${r.total} صفقة (ارتداد $bounce / اختراق ${sigs.length - bounce}) '
            '→ ${rate.toStringAsFixed(0)}% (التعادل ${be.toStringAsFixed(0)}%)');
      }
    }
  }
  return buf.toString();
}

/// وصف الحالة الحالية للسوق (اتجاه + أقرب مقاومة ودعم + ماذا لو كُسرت).
String ctxStateText(List<Candle> c) {
  final n = c.length;
  if (n < 260) return 'بيانات قليلة';
  final at = atr(c, 14);
  final a = at[n - 1].isNaN ? (c[n - 1].high - c[n - 1].low) : at[n - 1];
  final cl = [for (final k in c) k.close];
  final tr = _trendAt(c, ema(cl, 50), ema(cl, 200), n - 1);
  final px = c[n - 1].close;
  double? res, sup;
  for (var p = n - 4; p >= math.max(5, n - 300); p--) {
    var isH = true, isL = true;
    for (var j = p - 5; j <= p + 3; j++) {
      if (j == p) continue;
      if (c[j].high > c[p].high) isH = false;
      if (c[j].low < c[p].low) isL = false;
    }
    if (isH && c[p].high > px && (res == null || c[p].high < res)) {
      var ok = true;
      for (var j = p + 1; j < n; j++) {
        if (c[j].close > c[p].high) {
          ok = false;
          break;
        }
      }
      if (ok) res = c[p].high;
    }
    if (isL && c[p].low < px && (sup == null || c[p].low > sup)) {
      var ok = true;
      for (var j = p + 1; j < n; j++) {
        if (c[j].close < c[p].low) {
          ok = false;
          break;
        }
      }
      if (ok) sup = c[p].low;
    }
  }
  final b = StringBuffer();
  b.writeln('الاتجاه: ${tr > 0 ? "صاعد" : tr < 0 ? "هابط" : "عرضي"}');
  b.writeln('السعر: ${px.toStringAsFixed(2)}');
  if (res != null) {
    final d = (res - px) / a;
    b.writeln('أقرب مقاومة: ${res.toStringAsFixed(2)} (${d.toStringAsFixed(1)} ATR)'
        '${d <= 0.5 ? " ← السعر داخل المنطقة" : ""}');
    b.writeln('   لو أُغلق فوقها: تتحول لدعم، انتظر إعادة اختبار للشراء');
  }
  if (sup != null) {
    final d = (px - sup) / a;
    b.writeln('أقرب دعم: ${sup.toStringAsFixed(2)} (${d.toStringAsFixed(1)} ATR)'
        '${d <= 0.5 ? " ← السعر داخل المنطقة" : ""}');
    b.writeln('   لو أُغلق تحتها: تتحول لمقاومة، انتظر إعادة اختبار للبيع');
  }
  final sigs = ctxSignals(c);
  if (sigs.isNotEmpty && sigs.last.i >= n - 3) {
    final s = sigs.last;
    b.writeln('\nإشارة حديثة: ${s.dir > 0 ? "شراء" : "بيع"} (${s.kind})\n'
        'دخول ${s.entry.toStringAsFixed(2)} | وقف ${s.sl.toStringAsFixed(2)} | هدف ${s.tp.toStringAsFixed(2)}');
  } else {
    b.writeln('\nلا توجد إشارة حديثة');
  }
  return b.toString();
}
