import '../models.dart';
import 'forecast.dart';
import 'indicators.dart';

/// مؤشر ALL: يجمع إشارات AAB و Alka، ويقبل فقط إشارات "الشمعة الصغيرة"
/// (مدى شمعة الإشارة ≤ 0.94 × ATR)، مع صفقة واحدة في كل مرة.
class AllResult {
  final List<PastSignal> signals;
  final List<String> sources;
  final List<PendingSetup> pending;
  final List<String> pendingSrc;
  final String tag;
  final Set<int> extra;
  const AllResult(
    this.signals,
    this.sources,
    this.pending,
    this.pendingSrc, [
    this.tag = 'ALL',
    this.extra = const {},
  ]);
  static const empty = AllResult([], [], [], []);
  int get wins => signals.where((s) => s.result > 0).length;
  int get losses => signals.where((s) => s.result < 0).length;
  int get closed => wins + losses;
  double get winRate => closed == 0 ? 0 : wins / closed;
  static String _src(String s) {
    final m = RegExp(r'^K(\d)(?:\|(\d+))?$').firstMatch(s);
    if (m == null) return 'من $s';
    final n = int.parse(m.group(1)!);
    final agree = m.group(2);
    return '${n > 0 ? '⭐' * n : 'بدون نجوم'}${agree != null ? ' • $agree مؤشرات متفقة' : ''}';
  }

  Decision get decision {
    final oi = signals.lastIndexWhere((x) => x.exitI < 0);
    if (oi >= 0) {
      final sg = signals[oi];
      final side = sg.dir > 0 ? 'شراء' : 'بيع';
      final st = sg.curStop.isNaN
          ? (sg.result >= 1 ? sg.entry : sg.sl)
          : sg.curStop;
      return Decision(
        1,
        sg.dir,
        sg.entry,
        st,
        sg.tp1,
        sg.tp2,
        '$tag $side — صفقة مفتوحة',
        '${_src(sources[oi])}: ${sg.why}',
        (sg.entry - sg.sl).abs(),
      );
    }
    if (pending.isNotEmpty) {
      final p = pending.first;
      return Decision(
        2,
        p.dir,
        p.trigger,
        p.sl,
        p.tp1,
        p.tp2,
        '$tag ${p.dir > 0 ? 'شراء' : 'بيع'} ينتظر التأكيد',
        '${_src(pendingSrc.first)}: ${p.cond}',
        (p.trigger - p.sl).abs(),
      );
    }
    return Decision(
      0,
      0,
      double.nan,
      double.nan,
      double.nan,
      double.nan,
      '$tag: لا توجد إشارة',
      '',
    );
  }
}

AllResult mergeEngines(AllResult up, AllResult dn, String tag) {
  final all = <(PastSignal, String)>[
    for (final (q, s) in up.signals.indexed) (s, up.sources[q]),
    for (final (q, s) in dn.signals.indexed) (s, dn.sources[q]),
  ]..sort((x, y) => x.$1.i.compareTo(y.$1.i));
  return AllResult(
    [for (final x in all) x.$1],
    [for (final x in all) x.$2],
    [...up.pending, ...dn.pending],
    [...up.pendingSrc, ...dn.pendingSrc],
    tag,
  );
}

AllResult combineAll(
  List<Candle> c,
  List<PastSignal> aab,
  List<PendingSetup> aabPending,
  List<PastSignal> alka,
  List<PendingSetup> alkaPending, {
  double maxCandle = 0.94,
  List<PastSignal> zero = const [],
  List<PendingSetup> zeroPending = const [],
  String tag = 'ALL',
}) {
  final n = c.length;
  if (n < 20) return AllResult.empty;
  final at = atr(c, 14);
  bool small(int i) {
    if (i < 0 || i >= n) return false;
    final a = at[i].isNaN ? c[i].high - c[i].low : at[i];
    return a > 0 && (c[i].high - c[i].low) / a <= maxCandle;
  }

  const prio = {'0.1': 0, 'AAB': 1, 'Alka': 2};
  final cands =
      <(PastSignal, String)>[
        for (final s in zero) (s, '0.1'),
        for (final s in aab)
          if (small(s.i)) (s, 'AAB'),
        for (final s in alka)
          if (small(s.i)) (s, 'Alka'),
      ]..sort(
        (x, y) => x.$1.i != y.$1.i
            ? x.$1.i.compareTo(y.$1.i)
            : prio[x.$2]!.compareTo(prio[y.$2]!),
      );
  final sigs = <PastSignal>[], src = <String>[];
  var busy = -1;
  for (final (s, from) in cands) {
    if (s.i <= busy) continue;
    sigs.add(s);
    src.add(from);
    busy = s.exitI < 0 ? n : s.exitI;
  }
  final pend = <PendingSetup>[], pendSrc = <String>[];
  if (busy < n)
    for (final (l, from) in [
      (zeroPending, '0.1'),
      (aabPending, 'AAB'),
      (alkaPending, 'Alka'),
    ])
      for (final p in l) {
        if (pend.isEmpty && (from == '0.1' || small(p.i)) && p.i > busy) {
          pend.add(p);
          pendSrc.add(from);
        }
      }
  return AllResult(sigs, src, pend, pendSrc, tag);
}

AllResult combineMp2(
  List<Candle> c,
  List<PastSignal> aab,
  List<PendingSetup> aabPending,
  List<PastSignal> alka,
  List<PendingSetup> alkaPending, {
  List<PastSignal> zero = const [],
  List<PendingSetup> zeroPending = const [],
}) {
  final at = atr(c, 14);
  bool allowed(int i) {
    if (i < 0 || i >= c.length) return false;
    final a = at[i].isNaN ? c[i].high - c[i].low : at[i];
    return a > 0 && (c[i].high - c[i].low) / a <= 0.85;
  }

  return combineAll(
    c,
    aab,
    aabPending,
    alka,
    alkaPending,
    zero: [
      for (final s in zero)
        if (allowed(s.i)) s,
    ],
    zeroPending: [
      for (final p in zeroPending)
        if (allowed(p.i)) p,
    ],
    tag: 'Mp2',
  );
}

/// AAB Prime Adaptive: محرك مستقل من المكونات الخام مع تأكيدات حسب الفريم؛ لا يعتمد على Mp أو Mp2.
AllResult combinePrimeAdaptive(
  String tf,
  AllResult base, {
  List<PastSignal> dm = const [],
  List<PastSignal> st = const [],
  List<PastSignal> sm = const [],
  List<PastSignal> km = const [],
  List<PendingSetup> dmPending = const [],
  List<PendingSetup> smPending = const [],
}) {
  bool confirmed(int i, int dir) {
    bool hit(List<PastSignal> xs) => xs.any((x) => x.i == i && x.dir == dir);
    if (tf == '4h') return true;
    if (tf == '1d') return hit(dm) || hit(sm);
    if (tf == '1h') return hit(dm) || hit(st) || hit(sm) || hit(km);
    return hit(dm) || hit(st) || hit(sm) || hit(km);
  }

  bool pConfirmed(int i, int dir) {
    bool hit(List<PendingSetup> xs) => xs.any((x) => x.i == i && x.dir == dir);
    if (tf == '4h') return true;
    if (tf == '1d') return hit(dmPending) || hit(smPending);
    return hit(dmPending) || hit(smPending);
  }

  final sig = <PastSignal>[];
  final src = <String>[];
  for (final (i, s) in base.signals.indexed)
    if (confirmed(s.i, s.dir)) {
      sig.add(s);
      src.add('Prime');
    }
  final pend = <PendingSetup>[];
  final psrc = <String>[];
  for (final p in base.pending)
    if (pConfirmed(p.i, p.dir)) {
      pend.add(p);
      psrc.add('Prime');
    }
  return AllResult(sig, src, pend, psrc, 'Prime');
}
