import 'dart:math' as math;
import '../models.dart';
import 'indicators.dart';
import 'levels.dart' show killzone;

/// إشارة أوردر بلوك بنجوم (1 إلى 3). dir: 1 شراء، -1 بيع
class ObStarSignal {
  final int i, dir, stars;
  final double entry, sl, imp;
  final bool fvg, confirm, trend, prime;
  const ObStarSignal(this.i, this.dir, this.stars, this.entry, this.sl,
      this.imp, this.fvg, this.confirm, this.trend, this.prime);
}

class _Zn {
  final int born, dir;
  final double top, bottom, imp;
  final bool fvg;
  bool dead = false;
  _Zn(this.born, this.dir, this.top, this.bottom, this.imp, this.fvg);
}

/// ⭐   : اندفاع 0.8 ATR + كسر هيكل (10 شموع) + أول لمسة (بدون FVG وبدون تأكيد)
/// ⭐⭐  : ⭐ + اندفاع 1.2 + FVG + شمعة تأكيد عند اللمسة
/// ⭐⭐⭐ : ⭐⭐ + اندفاع 1.5 + مع اتجاه EMA200 + داخل كيل زون نشط
List<ObStarSignal> obStarSignals(
  List<Candle> c, {
  double baseImpulse = 0.8,
  int bosLook = 10,
  int maxAge = 100,
}) {
  final n = c.length;
  final out = <ObStarSignal>[];
  if (n < 260) return out;
  final at = atr(c, 14);
  final e200 = ema([for (final k in c) k.close], 200);
  final zones = <_Zn>[];
  final seen = <int>{};

  for (var i = bosLook + 2; i < n; i++) {
    final aNow = (at[i].isNaN || at[i] <= 0) ? (c[i].high - c[i].low) : at[i];

    // 1) فحص المناطق النشطة على الشمعة i
    for (final z in zones) {
      if (z.dead) continue;
      if (i - z.born > maxAge) {
        z.dead = true;
        continue;
      }
      final buy = z.dir > 0;
      if (buy ? c[i].close < z.bottom : c[i].close > z.top) {
        z.dead = true;
        continue;
      }
      final touched = buy ? c[i].low <= z.top : c[i].high >= z.bottom;
      if (!touched) continue;
      z.dead = true; // أول لمسة فقط

      final k = c[i];
      final entry = k.close;
      final sl = buy ? z.bottom - 0.2 * aNow : z.top + 0.2 * aNow;
      final risk = (entry - sl) * z.dir;
      if (risk <= 0 || risk > 4 * aNow) continue;

      final confirm = buy ? k.close > k.open : k.close < k.open;
      var trend = false;
      if (!e200[i].isNaN) {
        trend = buy ? k.close > e200[i] : k.close < e200[i];
      }
      final prime = killzone(k.time).prime;

      var stars = 1;
      if (z.imp >= 1.2 && z.fvg && confirm) {
        stars = 2;
        if (z.imp >= 1.5 && trend && prime) stars = 3;
      }
      out.add(ObStarSignal(
          i, z.dir, stars, entry, sl, z.imp, z.fvg, confirm, trend, prime));
    }
    zones.removeWhere((z) => z.dead);

    // 2) اكتشاف اندفاع على الشمعة k=i-1 (يُؤكَّد بالشمعة i، بدون نظر للمستقبل)
    final k = i - 1;
    final a = at[k];
    if (a.isNaN || a <= 0) continue;
    final body = (c[k].close - c[k].open).abs();
    final ratio = body / a;
    if (ratio < baseImpulse) continue;

    var hh = -double.infinity, ll = double.infinity;
    for (var j = k - bosLook; j < k; j++) {
      hh = math.max(hh, c[j].high);
      ll = math.min(ll, c[j].low);
    }

    if (c[k].close > c[k].open && c[k].close > hh) {
      final fvg = c[i].low > c[k - 1].high;
      for (var j = k - 1; j >= k - 6 && j >= 0; j--) {
        if (c[j].close < c[j].open) {
          if (seen.add(j * 2 + 1)) {
            zones.add(_Zn(i, 1, c[j].high, c[j].low, ratio, fvg));
          }
          break;
        }
      }
    } else if (c[k].close < c[k].open && c[k].close < ll) {
      final fvg = c[i].high < c[k - 1].low;
      for (var j = k - 1; j >= k - 6 && j >= 0; j--) {
        if (c[j].close > c[j].open) {
          if (seen.add(j * 2)) {
            zones.add(_Zn(i, -1, c[j].high, c[j].low, ratio, fvg));
          }
          break;
        }
      }
    }
  }
  return out;
}

/// الصفقات المغلقة والأرباح (الوقف أو الهدف أيهما أولاً، وإن لمسا معاً نحسبها خسارة).
({int total, int wins}) obStarEval(
    List<Candle> c, List<ObStarSignal> sigs, double rr) {
  var total = 0, wins = 0;
  for (final s in sigs) {
    final risk = (s.entry - s.sl) * s.dir;
    final tp = s.entry + s.dir * rr * risk;
    for (var j = s.i + 1; j < c.length; j++) {
      final hitSl = s.dir > 0 ? c[j].low <= s.sl : c[j].high >= s.sl;
      final hitTp = s.dir > 0 ? c[j].high >= tp : c[j].low <= tp;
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

String _line(String name, List<Candle> c, List<ObStarSignal> s, double rr) {
  final r = obStarEval(c, s, rr);
  final rate = r.total == 0 ? 0.0 : r.wins * 100 / r.total;
  return '$name: ${r.total} صفقة → ${rate.toStringAsFixed(0)}%';
}

/// تقرير الاختبار: كل مستوى لحاله، وتراكمياً، مع نقطة التعادل.
String obStarReport(List<Candle> c) {
  final all = obStarSignals(c);
  if (all.isEmpty) return 'لا توجد إشارات';
  final s1 = all.where((s) => s.stars == 1).toList();
  final s2 = all.where((s) => s.stars == 2).toList();
  final s3 = all.where((s) => s.stars == 3).toList();
  final c2 = all.where((s) => s.stars >= 2).toList();
  final b = StringBuffer();
  for (final rr in const [2.0, 1.5]) {
    final be = 100 / (1 + rr);
    b.writeln('── RR $rr (التعادل ${be.toStringAsFixed(0)}%) ──');
    b.writeln(_line('⭐ فقط', c, s1, rr));
    b.writeln(_line('⭐⭐ فقط', c, s2, rr));
    b.writeln(_line('⭐⭐⭐ فقط', c, s3, rr));
    b.writeln(_line('الكل', c, all, rr));
    b.writeln(_line('⭐⭐ وأعلى', c, c2, rr));
    b.writeln('');
  }
  return b.toString();
}
