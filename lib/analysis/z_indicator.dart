import 'dart:math' as math;
import '../models.dart';
import '../services/settings_service.dart';
import 'indicators.dart';
import 'levels.dart';
import 'pro.dart';
import 'signal_engine.dart';
import 'smc.dart';

class ZResult {
  final bool reliable;
  final int signal; // إشارة مؤكدة فقط: 1 شراء، -1 بيع، 0 لا شيء
  final double entry, sl, tp;
  final List<ChartMark> marks;
  final String report;
  final int lean; // اتجاه Z دائماً: 1 شراء، -1 بيع
  final int quality; // 2 موثوقة، 1 متوسطة، 0 ضعيفة
  const ZResult(this.reliable, this.signal, this.entry, this.sl, this.tp,
      this.marks, this.report,
      {this.lean = 0, this.quality = 0});
}

class _S {
  final int idx, dir, aligned, exitIdx;
  final double score;
  final bool win, trend, prime;
  final List<bool> vp; // [بدون, مع POC, ارتداد حافة, خروج من القيمة]
  const _S(this.idx, this.dir, this.aligned, this.score, this.win, this.exitIdx,
      this.trend, this.prime, this.vp);
}

const _vpNames = [
  'بدون',
  'مع POC',
  'ارتداد من حافة القيمة',
  'خروج من منطقة القيمة'
];

// يأخذ الصفقات المطابقة للشروط دون تداخل (لا صفقة جديدة قبل إغلاق السابقة)
(int, int, List<_S>) _take(
    List<_S> ss, double minScore, int minAl, bool rt, bool rp, int vm) {
  var last = -1, n = 0, w = 0;
  final picked = <_S>[];
  for (final x in ss) {
    if (x.idx <= last) continue;
    if (x.score < minScore || x.aligned < minAl) continue;
    if (rt && !x.trend) continue;
    if (rp && !x.prime) continue;
    if (!x.vp[vm]) continue;
    picked.add(x);
    n++;
    if (x.win) w++;
    last = x.exitIdx;
  }
  return (n, w, picked);
}

// هدف 2R ووقف 1R، مع خصم 0.05R تكلفة للصفقة
double _expR(int n, int w) => n == 0 ? 0.0 : (w * 2.0 - (n - w)) / n - 0.05;
String _pc(int n, int w) => n == 0 ? '-' : '${(w * 100 / n).toStringAsFixed(0)}%';

// هل الاتجاه مع EMA200؟
bool _trendOk(List<Candle> w, int d) {
  final cl = [for (final k in w) k.close];
  final e = ema(cl, 200).last;
  if (e.isNaN) return false;
  return d > 0 ? cl.last > e : cl.last < e;
}

// أوضاع Volume Profile: [بدون، مع POC، ارتداد من حافة القيمة، خروج من القيمة]
List<bool> _vpFlags(List<Candle> w, int d) {
  final vp = buildVp(w);
  if (vp == null) return const [true, false, false, false];
  final p = w.last.close;
  final band = vp.vah - vp.val;
  final withPoc = d > 0 ? p > vp.poc : p < vp.poc;
  final edge = band > 0 &&
      (d > 0 ? p <= vp.val + 0.25 * band : p >= vp.vah - 0.25 * band);
  final outside = d > 0 ? p > vp.vah : p < vp.val;
  return [true, withPoc, edge, outside];
}

Future<ZResult> runZ(
  List<Candle> c, {
  required AppSettings s,
  required MarketSymbol sym,
  void Function(double)? onProgress,
}) async {
  final n = c.length;
  if (n < 700) {
    return const ZResult(
        false, 0, 0, 0, 0, [], 'البيانات قليلة (نحتاج 700 شمعة على الأقل).');
  }
  final cfg = EngineConfig.current.copy(
      mode: 'vote', minScore: 0, minAligned: 0, htfGate: false, prune: false);
  const win = 300, hold = 60, step = 2;
  final first = math.max(win, n - 900);
  final total = ((n - 1 - first) / step).ceil();
  final samples = <_S>[];
  var cnt = 0;

  for (var i = first; i < n - 1; i += step) {
    final wnd = c.sublist(i - win + 1, i + 1);
    final sg = SignalEngine.analyze(wnd, s: s, sym: sym, cfg: cfg);
    final d = sg.score >= 0 ? 1 : -1;
    final risk = 1.5 * sg.atr;
    if (risk > 0) {
      final e = c[i].close;
      final sl = e - d * risk;
      final tp = e + d * 2 * risk;
      var res = 0, ex = -1;
      for (var j = i + 1; j < n && j <= i + hold; j++) {
        final hitSl = d > 0 ? c[j].low <= sl : c[j].high >= sl;
        final hitTp = d > 0 ? c[j].high >= tp : c[j].low <= tp;
        if (hitSl) {
          res = -1;
          ex = j;
          break;
        }
        if (hitTp) {
          res = 1;
          ex = j;
          break;
        }
      }
      if (res != 0) {
        samples.add(_S(i, d, sg.aligned, sg.score.abs(), res > 0, ex,
            _trendOk(wnd, d), killzone(c[i].time).prime, _vpFlags(wnd, d)));
      }
    }
    cnt++;
    if (cnt % 6 == 0) {
      onProgress?.call(cnt / total);
      await Future.delayed(Duration.zero); // لا نجمّد الواجهة
    }
  }

  if (samples.length < 60) {
    return const ZResult(false, 0, 0, 0, 0, [], 'لا توجد عينة كافية للاختبار.');
  }
  final cut = samples[(samples.length * 0.6).floor()].idx;
  final train = samples.where((x) => x.idx < cut).toList();
  final hold2 = samples.where((x) => x.idx >= cut).toList();

  // اختيار الحدود والفلاتر على التدريب فقط
  var bestS = 0.0, bestA = 0, bestVm = 0;
  var bestRt = false, bestRp = false;
  var bestE = -9.0;
  var found = false;
  for (final ms in const [0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0]) {
    for (final ma in const [0, 3, 5, 6, 7, 8]) {
      for (final rt in const [false, true]) {
        for (final rp in const [false, true]) {
          for (var vm = 0; vm < 4; vm++) {
            final t = _take(train, ms, ma, rt, rp, vm);
            if (t.$1 < 12) continue;
            final e = _expR(t.$1, t.$2);
            if (e > bestE) {
              bestE = e;
              bestS = ms;
              bestA = ma;
              bestRt = rt;
              bestRp = rp;
              bestVm = vm;
              found = true;
            }
          }
        }
      }
    }
  }
  if (!found) {
    return const ZResult(false, 0, 0, 0, 0, [], 'لم أجد إعداداً بعينة كافية.');
  }

  final base = _take(hold2, 0, 0, false, false, 0);
  final zh = _take(hold2, bestS, bestA, bestRt, bestRp, bestVm);
  final eBase = _expR(base.$1, base.$2);
  final eZ = _expR(zh.$1, zh.$2);
  final reliable = zh.$1 >= 10 && eZ >= 0.15;

  // اللحظة الحالية
  final wNow = c.sublist(n - win);
  final now = SignalEngine.analyze(wNow, s: s, sym: sym, cfg: cfg);
  final dNow = now.score >= 0 ? 1 : -1;
  final trNow = _trendOk(wNow, dNow);
  final prNow = killzone(c.last.time).prime;
  final vpNow = _vpFlags(wNow, dNow);
  final passes = now.score.abs() >= bestS &&
      now.aligned >= bestA &&
      (!bestRt || trNow) &&
      (!bestRp || prNow) &&
      vpNow[bestVm];
  final quality = passes ? (reliable ? 2 : 1) : 0;
  final sigNow = quality == 2 ? dNow : 0;
  final e = c.last.close;
  final risk = 1.5 * now.atr;
  final sl = e - dNow * risk;
  final tp = e + dNow * 2 * risk;

  final all = _take(samples, bestS, bestA, bestRt, bestRp, bestVm).$3;
  final marks = <ChartMark>[
    for (final x in all)
      ChartMark(c[x.idx].ts, x.dir, x.dir > 0 ? 'Z▲' : 'Z▼')
  ];
  final out = marks.length > 30 ? marks.sublist(marks.length - 30) : marks;

  final b = StringBuffer()
    ..writeln('حُلّلت ${samples.length} لحظة تاريخية بمحركك الكامل.')
    ..writeln(
        'فلاتر Z المختارة: قوة ≥ ${bestS.toStringAsFixed(0)} | توافق ≥ $bestA | مع ترند EMA200: ${bestRt ? "نعم" : "لا"} | الجلسة الذهبية: ${bestRp ? "نعم" : "لا"} | Volume Profile: ${_vpNames[bestVm]}')
    ..writeln('— اختبار نهائي (بيانات لم تُستخدم في الاختيار) —')
    ..writeln(
        'المحرك بلا فلتر: ${base.$1} صفقة، نجاح ${_pc(base.$1, base.$2)}، توقع ${eBase.toStringAsFixed(2)}R')
    ..writeln(
        'Z: ${zh.$1} صفقة، نجاح ${_pc(zh.$1, zh.$2)}، توقع ${eZ.toStringAsFixed(2)}R')
    ..writeln('(نقطة التعادل عند RR 2 هي 33%)')
    ..writeln(
        '\nاتجاه Z الآن: ${dNow > 0 ? "شراء" : "بيع"} — الجودة: ${quality == 2 ? "موثوقة" : quality == 1 ? "متوسطة" : "ضعيفة"}')
    ..writeln(
        'دخول ${e.toStringAsFixed(2)} | وقف ${sl.toStringAsFixed(2)} | هدف ${tp.toStringAsFixed(2)}');
  if (quality == 2) {
    b.writeln('اجتاز الاختبار النهائي وتحققت شروطه الآن.');
  } else if (quality == 1) {
    b.writeln('شروطه متحققة لكن Z لم يُثبت تفوقه على هذا الإطار، فتعامل معها بحذر.');
  } else {
    b.writeln('الشروط غير متحققة الآن: هذا اتجاه فقط وليس إشارة دخول.');
  }
  b.writeln('ليست توصية مالية ولا تضمن الربح.');
  return ZResult(reliable, sigNow, e, sl, tp, out, b.toString(),
      lean: dNow, quality: quality);
}
