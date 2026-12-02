import 'dart:math' as math;
import '../models.dart';
import '../services/settings_service.dart';
import 'pro.dart';
import 'signal_engine.dart';

class ZResult {
  final bool reliable;
  final int signal; // 1 شراء، -1 بيع، 0 لا إشارة
  final double entry, sl, tp;
  final List<ChartMark> marks;
  final String report;
  const ZResult(this.reliable, this.signal, this.entry, this.sl, this.tp,
      this.marks, this.report);
}

class _S {
  final int idx, dir, aligned, exitIdx;
  final double score;
  final bool win;
  const _S(this.idx, this.dir, this.aligned, this.score, this.win, this.exitIdx);
}

// يأخذ الصفقات المطابقة للشروط دون تداخل (لا صفقة جديدة قبل إغلاق السابقة)
(int, int, List<_S>) _take(List<_S> ss, double minScore, int minAl) {
  var last = -1, n = 0, w = 0;
  final picked = <_S>[];
  for (final x in ss) {
    if (x.idx <= last) continue;
    if (x.score < minScore || x.aligned < minAl) continue;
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
    final sg = SignalEngine.analyze(c.sublist(i - win + 1, i + 1),
        s: s, sym: sym, cfg: cfg);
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
        samples.add(_S(i, d, sg.aligned, sg.score.abs(), res > 0, ex));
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

  // اختيار الحدود على التدريب فقط
  var bestS = 0.0, bestA = 0;
  var bestE = -9.0;
  var found = false;
  for (final ms in const [0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0]) {
    for (final ma in const [0, 3, 5, 6, 7, 8]) {
      final t = _take(train, ms, ma);
      if (t.$1 < 12) continue;
      final e = _expR(t.$1, t.$2);
      if (e > bestE) {
        bestE = e;
        bestS = ms;
        bestA = ma;
        found = true;
      }
    }
  }
  if (!found) {
    return const ZResult(false, 0, 0, 0, 0, [], 'لم أجد إعداداً بعينة كافية.');
  }

  final base = _take(hold2, 0, 0);
  final zh = _take(hold2, bestS, bestA);
  final eBase = _expR(base.$1, base.$2);
  final eZ = _expR(zh.$1, zh.$2);
  final reliable = zh.$1 >= 8 && eZ > 0;

  // اللحظة الحالية
  final now = SignalEngine.analyze(c.sublist(n - win), s: s, sym: sym, cfg: cfg);
  final dNow = now.score >= 0 ? 1 : -1;
  final passes = now.score.abs() >= bestS && now.aligned >= bestA;
  final sigNow = (reliable && passes) ? dNow : 0;
  final e = c.last.close;
  final risk = 1.5 * now.atr;
  final sl = e - dNow * risk;
  final tp = e + dNow * 2 * risk;

  final all = _take(samples, bestS, bestA).$3;
  final marks = <ChartMark>[
    for (final x in all)
      ChartMark(c[x.idx].ts, x.dir, x.dir > 0 ? 'Z▲' : 'Z▼')
  ];
  final out = marks.length > 30 ? marks.sublist(marks.length - 30) : marks;

  final b = StringBuffer()
    ..writeln('حُلّلت ${samples.length} لحظة تاريخية بمحركك الكامل.')
    ..writeln('حدود Z المختارة: قوة ≥ ${bestS.toStringAsFixed(0)} وتوافق ≥ $bestA')
    ..writeln('— اختبار نهائي (بيانات لم تُستخدم في الاختيار) —')
    ..writeln(
        'المحرك بلا فلتر: ${base.$1} صفقة، نجاح ${_pc(base.$1, base.$2)}، توقع ${eBase.toStringAsFixed(2)}R')
    ..writeln(
        'Z: ${zh.$1} صفقة، نجاح ${_pc(zh.$1, zh.$2)}، توقع ${eZ.toStringAsFixed(2)}R')
    ..writeln('(نقطة التعادل عند RR 2 هي 33%)');
  if (!reliable) {
    b.writeln('\nZ لم يثبت تفوقاً موثوقاً في الاختبار النهائي، فلا إشارة الآن.');
  } else if (sigNow == 0) {
    b.writeln('\nZ مؤهل، لكن الشرط غير متحقق على آخر شمعة. لا إشارة الآن.');
  } else {
    b.writeln(
        '\nإشارة Z: ${sigNow > 0 ? "شراء" : "بيع"} عند ${e.toStringAsFixed(2)}');
    b.writeln('الوقف ${sl.toStringAsFixed(2)} | الهدف ${tp.toStringAsFixed(2)}');
    b.writeln('ليست توصية مالية ولا تضمن الربح.');
  }
  return ZResult(reliable, sigNow, e, sl, tp, out, b.toString());
}
