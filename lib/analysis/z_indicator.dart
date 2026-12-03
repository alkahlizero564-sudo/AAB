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
  final double entry, sl, tp; // tp = TP2
  final List<ChartMark> marks;
  final String report;
  final int lean; // اتجاه Z دائماً: 1 شراء، -1 بيع
  final int quality; // 2 موثوقة، 1 متوسطة، 0 ضعيفة
  final double tp1;
  final Map<String, double> stats; // أرقام الاختبار للتصدير الدفعي
  const ZResult(this.reliable, this.signal, this.entry, this.sl, this.tp,
      this.marks, this.report,
      {this.lean = 0,
      this.quality = 0,
      this.tp1 = 0,
      this.stats = const <String, double>{}});
}

// نماذج الخروج: k = a*3 + b  (a: وقف، b: هدف)
// وضع القواعد الثابتة: true = قاعدة واحدة مكتوبة مسبقاً (لا بحث على البيانات)
const bool fixedRules = true;
const _slMs = [1.0, 1.5, 2.0];
const _rrs = [1.5, 2.0, 3.0];
const _fNames = [
  'ترند EMA200',
  'الجلسة الذهبية',
  'الإطار الأعلى',
  'ADX ≥ 20',
  'شمعة تأكيد',
  'King',
  'الإجماع',
  'النجوم',
  'سحب سيولة',
  'FVG',
  'كسر هيكل',
  'تباعد RSI',
  'PDH/PDL',
];
const _vpNames = [
  'بدون',
  'مع POC',
  'ارتداد من حافة القيمة',
  'خروج من منطقة القيمة'
];

class _S {
  final int idx, dir, aligned;
  final double score;
  final List<bool> win, f, vp;
  final List<int> ex;
  const _S(this.idx, this.dir, this.aligned, this.score, this.win, this.ex,
      this.f, this.vp);
}

// صفقات مطابقة للشروط دون تداخل
(int, int, List<_S>) _take(
    List<_S> ss, int k, double ms, int ma, int mask, int vm) {
  var last = -1, n = 0, w = 0;
  final picked = <_S>[];
  for (final x in ss) {
    if (x.idx <= last || x.ex[k] < 0) continue;
    if (x.score < ms || x.aligned < ma || !x.vp[vm]) continue;
    var ok = true;
    for (var b = 0; b < _fNames.length; b++) {
      if (((mask >> b) & 1) == 1 && !x.f[b]) {
        ok = false;
        break;
      }
    }
    if (!ok) continue;
    picked.add(x);
    n++;
    if (x.win[k]) w++;
    last = x.ex[k];
  }
  return (n, w, picked);
}

// التوقع بوحدة R بعد خصم تكلفة 0.05R للصفقة
double _expR(int n, int w, double rr) =>
    n == 0 ? 0.0 : (w * rr - (n - w)) / n - 0.05;
String _pc(int n, int w) => n == 0 ? '-' : '${(w * 100 / n).toStringAsFixed(0)}%';
int _pop(int m) {
  var c = 0;
  while (m > 0) {
    c += m & 1;
    m >>= 1;
  }
  return c;
}

bool _trendOk(List<Candle> w, int d) {
  final cl = [for (final k in w) k.close];
  final e = ema(cl, 200).last;
  if (e.isNaN) return false;
  return d > 0 ? cl.last > e : cl.last < e;
}

// اتجاه الإطار الأعلى: نجمّع كل 4 شموع ونقرأ EMA20/50
bool _htfOk(List<Candle> w, int d) {
  const f = 4;
  final cl = <double>[];
  for (var i = w.length - 1; i >= 0; i -= f) {
    cl.add(w[i].close);
  }
  final h = cl.reversed.toList();
  if (h.length < 55) return false;
  final e20 = ema(h, 20).last, e50 = ema(h, 50).last;
  if (e20.isNaN || e50.isNaN) return false;
  return d > 0
      ? (h.last > e20 && e20 > e50)
      : (h.last < e20 && e20 < e50);
}

// سحب سيولة: كسر قاع/قمة آخر 20 شمعة في آخر 5 شموع ثم إغلاق السعر داخلها
bool _sweep(List<Candle> w, int d) {
  final n = w.length;
  if (n < 30) return false;
  for (var t = n - 5; t < n; t++) {
    var lo = double.infinity, hi = -double.infinity;
    for (var q = t - 20; q < t; q++) {
      lo = math.min(lo, w[q].low);
      hi = math.max(hi, w[q].high);
    }
    if (d > 0 && w[t].low < lo && w.last.close > lo) return true;
    if (d < 0 && w[t].high > hi && w.last.close < hi) return true;
  }
  return false;
}

// FVG: فجوة سعرية في اتجاه الصفقة خلال آخر 20 شمعة، والسعر ما زال فوقها (شراء) أو تحتها (بيع)
bool _fvg(List<Candle> w, int d) {
  final n = w.length;
  final px = w.last.close;
  for (var k = n - 20; k < n; k++) {
    if (k < 2) continue;
    if (d > 0) {
      final bot = w[k - 2].high, top = w[k].low;
      if (top > bot && px > top) return true;
    } else {
      final top = w[k - 2].low, bot = w[k].high;
      if (bot < top && px < bot) return true;
    }
  }
  return false;
}

// كسر الهيكل: إغلاق آخر شمعة فوق قمة آخر 20 شمعة (شراء) أو تحت قاعها (بيع)
bool _bos(List<Candle> w, int d) {
  final n = w.length;
  if (n < 22) return false;
  var lo = double.infinity, hi = -double.infinity;
  for (var q = n - 21; q < n - 1; q++) {
    lo = math.min(lo, w[q].low);
    hi = math.max(hi, w[q].high);
  }
  return d > 0 ? w.last.close > hi : w.last.close < lo;
}

// RSI (Wilder) كسلسلة كاملة
List<double> _rsiSeries(List<double> cl, int p) {
  final out = List<double>.filled(cl.length, double.nan);
  if (cl.length <= p) return out;
  var g = 0.0, l = 0.0;
  for (var i = 1; i <= p; i++) {
    final d = cl[i] - cl[i - 1];
    if (d > 0) {
      g += d;
    } else {
      l -= d;
    }
  }
  g /= p;
  l /= p;
  out[p] = l == 0 ? 100 : 100 - 100 / (1 + g / l);
  for (var i = p + 1; i < cl.length; i++) {
    final d = cl[i] - cl[i - 1];
    g = (g * (p - 1) + (d > 0 ? d : 0)) / p;
    l = (l * (p - 1) + (d < 0 ? -d : 0)) / p;
    out[i] = l == 0 ? 100 : 100 - 100 / (1 + g / l);
  }
  return out;
}

// تباعد RSI على نقاط السوينغ: آخر قاعين (شراء) أو قمتين (بيع) مؤكدتين، والثانية حديثة
// ملاحظة: النقطة لا تُؤكَّد إلا بعد 3 شموع، لذلك فيها تأخير صغير متعمد
bool _divergence(List<Candle> w, int d) {
  final n = w.length;
  if (n < 60) return false;
  final rsi = _rsiSeries([for (final k in w) k.close], 14);
  final piv = <int>[];
  for (var j = n - 40; j <= n - 4; j++) {
    if (j < 3) continue;
    var isPiv = true;
    for (var q = j - 3; q <= j + 3 && isPiv; q++) {
      if (q == j) continue;
      if (d > 0 ? w[q].low < w[j].low : w[q].high > w[j].high) isPiv = false;
    }
    if (isPiv) piv.add(j);
  }
  if (piv.length < 2) return false;
  final p2 = piv.last, p1 = piv[piv.length - 2];
  if (p2 < n - 15) return false;
  if (rsi[p1].isNaN || rsi[p2].isNaN) return false;
  return d > 0
      ? (w[p2].low < w[p1].low && rsi[p2] > rsi[p1])
      : (w[p2].high > w[p1].high && rsi[p2] < rsi[p1]);
}

// اختراق أعلى أو أدنى اليوم السابق (بالتوقيت UTC) مع إغلاق الشمعة الحالية خارجه
// ملاحظة: يفترض أن ts بالثواني، وأن اليوم يبدأ عند منتصف ليل UTC
bool _pdLevels(List<Candle> w, int d) {
  final today = w.last.ts ~/ 86400;
  var hi = -double.infinity, lo = double.infinity;
  var any = false;
  for (final k in w) {
    if (k.ts ~/ 86400 == today - 1) {
      any = true;
      hi = math.max(hi, k.high);
      lo = math.min(lo, k.low);
    }
  }
  if (!any) return false;
  return d > 0 ? w.last.close > hi : w.last.close < lo;
}

// هل ظهرت إشارة (الشمعة، الاتجاه) في آخر 3 شموع من النافذة؟
bool _recent(List<Candle> w, int d, Set<(int, int)> set) {
  if (set.isEmpty) return false;
  for (var t = 0; t < 3 && t < w.length; t++) {
    if (set.contains((w[w.length - 1 - t].ts, d))) return true;
  }
  return false;
}

List<bool> _feats(List<Candle> w, int d, DateTime t, Set<(int, int)> king,
    Set<(int, int)> vote, Set<(int, int)> star) {
  final adxV = adxCalc(w).adx.last;
  final k = w.last;
  return [
    _trendOk(w, d),
    killzone(t).prime,
    _htfOk(w, d),
    !adxV.isNaN && adxV >= 20,
    d > 0 ? k.close > k.open : k.close < k.open,
    _recent(w, d, king),
    _recent(w, d, vote),
    _recent(w, d, star),
    _sweep(w, d),
    _fvg(w, d),
    _bos(w, d),
    _divergence(w, d),
    _pdLevels(w, d),
  ];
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
  Set<(int, int)> king = const {},
  Set<(int, int)> vote = const {},
  Set<(int, int)> star = const {},
  int extra = -1, // -1 بلا إضافة، 11 تباعد RSI، 12 PDH/PDL
}) async {
  final n = c.length;
  if (n < 700) {
    return const ZResult(
        false, 0, 0, 0, 0, [], 'البيانات قليلة (نحتاج 700 شمعة على الأقل).');
  }
  final cfg = EngineConfig.current.copy(
      mode: 'vote', minScore: 0, minAligned: 0, htfGate: false, prune: false);
  const win = 300, hold = 80, step = 2;
  // نستخدم تاريخاً أطول (حتى 2000 شمعة) لأن حجم العينة هو أكبر نقص في Z
  final first = math.max(win, n - 2000);
  final total = ((n - 1 - first) / step).ceil();
  final samples = <_S>[];
  var cnt = 0;

  for (var i = first; i < n - 1; i += step) {
    final wnd = c.sublist(i - win + 1, i + 1);
    final sg = SignalEngine.analyze(wnd, s: s, sym: sym, cfg: cfg);
    final d = sg.score >= 0 ? 1 : -1;
    if (sg.atr > 0) {
      final en = c[i].close;
      final wins = List<bool>.filled(9, false);
      final exs = List<int>.filled(9, -1);
      for (var a = 0; a < 3; a++) {
        for (var b = 0; b < 3; b++) {
          final k = a * 3 + b;
          final risk = _slMs[a] * sg.atr;
          final sl = en - d * risk;
          final tp = en + d * _rrs[b] * risk;
          for (var j = i + 1; j < n && j <= i + hold; j++) {
            final hitSl = d > 0 ? c[j].low <= sl : c[j].high >= sl;
            final hitTp = d > 0 ? c[j].high >= tp : c[j].low <= tp;
            if (hitSl) {
              exs[k] = j;
              break;
            }
            if (hitTp) {
              wins[k] = true;
              exs[k] = j;
              break;
            }
          }
        }
      }
      samples.add(_S(i, d, sg.aligned, sg.score.abs(), wins, exs,
          _feats(wnd, d, c[i].time, king, vote, star), _vpFlags(wnd, d)));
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

  // المرحلة 1: أفضل نموذج خروج (وقف + هدف) بلا فلاتر، على التدريب
  var bk = 4; // 1.5 ATR / 2R افتراضياً
  var bkE = -9.0;
  for (var k = 0; k < 9; k++) {
    final t = _take(train, k, 0, 0, 0, 0);
    if (t.$1 < 20) continue;
    final e = _expR(t.$1, t.$2, _rrs[k % 3]);
    if (e > bkE) {
      bkE = e;
      bk = k;
    }
  }
  if (fixedRules) bk = 4; // وقف 1.5×ATR وهدف 2R
  final rr = _rrs[bk % 3];
  final slM = _slMs[bk ~/ 3];

  // المرحلة 2: أفضل فلاتر (بحد أقصى فلترين) على التدريب
  final masks = [
    for (var m = 0; m < (1 << _fNames.length); m++)
      if (_pop(m) <= 2) m
  ];
  var bestS = 0.0, bestA = 0, bestMask = 0, bestVm = 0;
  var bestE = -9.0;
  for (final ms in const [0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0]) {
    for (final ma in const [0, 3, 5, 6, 7, 8]) {
      for (final mask in masks) {
        for (var vm = 0; vm < 4; vm++) {
          final t = _take(train, bk, ms, ma, mask, vm);
          if (t.$1 < 20) continue;
          final e = _expR(t.$1, t.$2, rr);
          if (e > bestE) {
            bestE = e;
            bestS = ms;
            bestA = ma;
            bestMask = mask;
            bestVm = vm;
          }
        }
      }
    }
  }
  // قاعدة البساطة: لا فلتر إلا إذا تفوق بوضوح على "بلا فلتر"
  final tb = _take(train, bk, 0, 0, 0, 0);
  final eTb = _expR(tb.$1, tb.$2, rr);
  if (bestE < eTb + 0.30) {
    bestS = 0;
    bestA = 0;
    bestMask = 0;
    bestVm = 0;
  }

  if (fixedRules) {
    // ترند EMA200 + ADX ≥ 20، بلا Volume Profile، ومعه فلتر إضافي واحد إن طُلب
    bestS = 0;
    bestA = 0;
    bestMask = (1 << 0) | (1 << 3) | (extra >= 0 ? (1 << extra) : 0);
    bestVm = 0;
  }
  final base = _take(hold2, bk, 0, 0, 0, 0);
  final zh = _take(hold2, bk, bestS, bestA, bestMask, bestVm);
  final eBase = _expR(base.$1, base.$2, rr);
  final eZ = _expR(zh.$1, zh.$2, rr);
  // موثوقة تتطلب عينة أكبر وتفوقاً واضحاً على المحرك بلا فلتر
  final reliable = zh.$1 >= 30 && eZ >= 0.15 && eZ >= eBase + 0.10;

  // اللحظة الحالية
  final wNow = c.sublist(n - win);
  final now = SignalEngine.analyze(wNow, s: s, sym: sym, cfg: cfg);
  final dNow = now.score >= 0 ? 1 : -1;
  final fNow = _feats(wNow, dNow, c.last.time, king, vote, star);
  final vpNow = _vpFlags(wNow, dNow);
  var maskOk = true;
  for (var b = 0; b < _fNames.length; b++) {
    if (((bestMask >> b) & 1) == 1 && !fNow[b]) maskOk = false;
  }
  final passes = now.score.abs() >= bestS &&
      now.aligned >= bestA &&
      maskOk &&
      vpNow[bestVm];
  final quality = passes ? (reliable ? 2 : 1) : 0;
  final sigNow = quality == 2 ? dNow : 0;
  final px = c.last.close;
  final risk = slM * now.atr;
  final sl = px - dNow * risk;
  final tp1 = px + dNow * 1.0 * risk;
  final tp2 = px + dNow * rr * risk;

  final all = _take(samples, bk, bestS, bestA, bestMask, bestVm).$3;
  final marks = <ChartMark>[
    for (final x in all)
      ChartMark(c[x.idx].ts, x.dir, x.dir > 0 ? 'Z▲' : 'Z▼')
  ];
  // نرسل كل العلامات، والرسم يقتصر على الشموع المرئية فقط
  final out = marks;

  final used = <String>[
    for (var b = 0; b < _fNames.length; b++)
      if (((bestMask >> b) & 1) == 1) _fNames[b],
    if (bestVm > 0) 'Volume Profile: ${_vpNames[bestVm]}',
  ];
  final be = (100 / (1 + rr)).toStringAsFixed(0);
  final b = StringBuffer()
    ..writeln('حُلّلت ${samples.length} لحظة تاريخية بمحركك الكامل.')
    ..writeln(fixedRules
        ? 'وضع القواعد الثابتة: ترند EMA200 + ADX ≥ 20، وقف 1.5×ATR، هدف 2R (لم تُختر من البيانات)'
        : 'وضع البحث التلقائي عن أفضل قواعد')
    ..writeln('الخروج المختار: وقف ${slM}×ATR | هدف ${rr}R')
    ..writeln(
        'الفلاتر المختارة: قوة ≥ ${bestS.toStringAsFixed(0)} | توافق ≥ $bestA | ${used.isEmpty ? "بلا فلاتر إضافية" : used.join(" + ")}')
    ..writeln('— اختبار نهائي (بيانات لم تُستخدم في الاختيار) —')
    ..writeln(
        'المحرك بلا فلتر: ${base.$1} صفقة، نجاح ${_pc(base.$1, base.$2)}، توقع ${eBase.toStringAsFixed(2)}R')
    ..writeln(
        'Z: ${zh.$1} صفقة، نجاح ${_pc(zh.$1, zh.$2)}، توقع ${eZ.toStringAsFixed(2)}R')
    ..writeln('(نقطة التعادل عند هذا الهدف هي $be%)')
    ..writeln(
        '\nاتجاه Z الآن: ${dNow > 0 ? "شراء" : "بيع"} — الجودة: ${quality == 2 ? "موثوقة" : quality == 1 ? "متوسطة" : "ضعيفة"}')
    ..writeln(
        'دخول ${px.toStringAsFixed(2)} | وقف ${sl.toStringAsFixed(2)}')
    ..writeln(
        'TP1 ${tp1.toStringAsFixed(2)} | TP2 ${tp2.toStringAsFixed(2)}');
  if (quality == 2) {
    b.writeln('اجتاز الاختبار النهائي وتحققت شروطه الآن.');
  } else if (quality == 1) {
    b.writeln('شروطه متحققة لكن Z لم يُثبت تفوقه على هذا الإطار، فتعامل معها بحذر.');
  } else {
    b.writeln('الشروط غير متحققة الآن: هذا اتجاه فقط وليس إشارة دخول.');
  }
  b.writeln('ليست توصية مالية ولا تضمن الربح.');
  return ZResult(reliable, sigNow, px, sl, tp2, out, b.toString(),
      lean: dNow,
      quality: quality,
      tp1: tp1,
      stats: {
        'nZ': zh.$1.toDouble(),
        'wZ': zh.$2.toDouble(),
        'eZ': eZ,
        'nB': base.$1.toDouble(),
        'eB': eBase,
      });
}
