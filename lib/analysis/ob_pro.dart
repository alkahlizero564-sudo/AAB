import '../models.dart';
import 'indicators.dart';

/// إشارة أوردر بلوك + FVG. dir: 1 شراء، -1 بيع
class ObSignal {
  final int i, dir, zoneI;
  final double entry, sl, tp, zTop, zBottom;
  const ObSignal(this.i, this.dir, this.zoneI, this.entry, this.sl, this.tp,
      this.zTop, this.zBottom);
}

class _Z {
  final int born, dir;
  final double top, bottom;
  bool dead = false;
  _Z(this.born, this.dir, this.top, this.bottom);
}

List<ObSignal> obProSignals(
  List<Candle> c, {
  double impulse = 1.5,
  int bosLook = 20,
  double rr = 2.0,
  int maxAge = 100,
}) {
  final n = c.length;
  final out = <ObSignal>[];
  if (n < bosLook + 10) return out;
  final at = atr(c, 14);
  final zones = <_Z>[];

  for (var i = bosLook + 2; i < n; i++) {
    // 1) فحص المناطق النشطة على الشمعة i
    for (final z in zones) {
      if (z.dead) continue;
      if (i - z.born > maxAge) {
        z.dead = true;
        continue;
      }
      final a = at[i].isNaN ? (c[i].high - c[i].low) : at[i];
      if (z.dir > 0) {
        if (c[i].close < z.bottom) {
          z.dead = true;
        } else if (c[i].low <= z.top) {
          z.dead = true; // أول لمسة فقط
          if (c[i].close > c[i].open && c[i].close > z.bottom) {
            final entry = c[i].close;
            final sl = z.bottom - 0.2 * a;
            final risk = entry - sl;
            if (risk > 0) {
              out.add(ObSignal(i, 1, z.born, entry, sl, entry + rr * risk,
                  z.top, z.bottom));
            }
          }
        }
      } else {
        if (c[i].close > z.top) {
          z.dead = true;
        } else if (c[i].high >= z.bottom) {
          z.dead = true;
          if (c[i].close < c[i].open && c[i].close < z.top) {
            final entry = c[i].close;
            final sl = z.top + 0.2 * a;
            final risk = sl - entry;
            if (risk > 0) {
              out.add(ObSignal(i, -1, z.born, entry, sl, entry - rr * risk,
                  z.top, z.bottom));
            }
          }
        }
      }
    }
    zones.removeWhere((z) => z.dead);

    // 2) اكتشاف اندفاع جديد على الشمعة k=i-1 (تأكيده بالشمعة i)
    final k = i - 1;
    final a = at[k];
    if (a.isNaN || a <= 0) continue;
    final body = (c[k].close - c[k].open).abs();
    if (body < impulse * a) continue;

    var hh = -double.infinity, ll = double.infinity;
    for (var j = k - bosLook; j < k; j++) {
      if (c[j].high > hh) hh = c[j].high;
      if (c[j].low < ll) ll = c[j].low;
    }

    if (c[k].close > c[k].open && c[k].close > hh && c[i].low > c[k - 1].high) {
      for (var j = k - 1; j >= k - 6 && j >= 0; j--) {
        if (c[j].close < c[j].open) {
          zones.add(_Z(i, 1, c[j].high, c[j].low));
          break;
        }
      }
    } else if (c[k].close < c[k].open &&
        c[k].close < ll &&
        c[i].high < c[k - 1].low) {
      for (var j = k - 1; j >= k - 6 && j >= 0; j--) {
        if (c[j].close > c[j].open) {
          zones.add(_Z(i, -1, c[j].high, c[j].low));
          break;
        }
      }
    }
  }
  return out;
}

/// نسبة نجاح سريعة: يقيس هل الهدف (rr) اتحقق قبل الوقف. (للاختبار فقط)
({int total, int wins, double winRate}) obProQuickTest(List<Candle> c) {
  final sigs = obProSignals(c);
  var wins = 0, total = 0;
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
  return (total: total, wins: wins, winRate: total == 0 ? 0 : wins / total);
}

/// يجرب عدة إعدادات ويرجع نصاً جاهزاً للعرض.
String obProSweep(List<Candle> c) {
  final buf = StringBuffer();
  const impulses = [1.0, 1.25, 1.5];
  const looks = [10, 20];
  for (final imp in impulses) {
    for (final lk in looks) {
      final sigs = obProSignals(c, impulse: imp, bosLook: lk);
      var wins = 0, total = 0;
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
      final rate = total == 0 ? 0.0 : wins * 100 / total;
      buf.writeln('اندفاع $imp | نظرة $lk → $total صفقة، ${rate.toStringAsFixed(0)}%');
    }
  }
  return buf.toString();
}
