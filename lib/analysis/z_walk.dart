import 'dart:math' as math;
import '../models.dart';
import '../services/settings_service.dart';
import 'indicators.dart';
import 'levels.dart';
import 'pro.dart';
import 'signal_engine.dart';
import 'smc.dart';

// اختبار متدحرج لقاعدة Z الأساسية، وهي ثابتة (لا بحث ولا ضبط):
// ترند EMA200 + ADX ≥ 20، وقف 1.5 ATR، هدف 2R، تكلفة 0.05R.
//
// المعيار الجديد (الإصدار 2) مكتوب قبل التشغيل:
//  - عدد الصفقات ≥ 150
//  - التوقع بعد التكلفة ≥ +0.10R
//  - التفوق على "بلا فلتر" ≥ +0.10R
//  - توقع موجب في 4 فترات من 5 على الأقل
//  - لا تأتي أكثر من 50% من الربح من فترة واحدة

const _win = 300, _hold = 80, _step = 2, _nBlocks = 5;
const _slMult = 1.5, _rr = 2.0;
const _minTrades = 150, _minE = 0.10, _minMargin = 0.10;
const _minPosBlocks = 4, _maxShare = 0.5;

class _Cand {
  final int i, exit;
  final double r;
  final bool ok;
  const _Cand(this.i, this.exit, this.r, this.ok);
}

class ZWalkResult {
  final int nZ, wZ, nB, wB;
  final double eZ, eB;
  final List<int> blockN;
  final List<double> blockE;
  final int posBlocks;
  final double maxShare;
  const ZWalkResult({
    required this.nZ,
    required this.wZ,
    required this.nB,
    required this.wB,
    required this.eZ,
    required this.eB,
    required this.blockN,
    required this.blockE,
    required this.posBlocks,
    required this.maxShare,
  });

  bool get pass =>
      nZ >= _minTrades &&
      eZ >= _minE &&
      eZ - eB >= _minMargin &&
      posBlocks >= _minPosBlocks &&
      maxShare <= _maxShare;
}

bool _passes(List<Candle> w, int d) {
  final cl = [for (final k in w) k.close];
  final e = ema(cl, 200).last;
  final adxV = adxCalc(w).adx.last;
  if (e.isNaN || adxV.isNaN) return false;
  final trend = d > 0 ? cl.last > e : cl.last < e;
  return trend && adxV >= 20;
}

ZWalkResult zWalk(List<Candle> c, AppSettings s, MarketSymbol sym) {
  final n = c.length;
  final cfg = EngineConfig.current.copy(
      mode: 'vote', minScore: 0, minAligned: 0, htfGate: false, prune: false);
  final cand = <_Cand>[];

  for (var i = _win - 1; i < n - 1; i += _step) {
    final wnd = c.sublist(i - _win + 1, i + 1);
    final sg = SignalEngine.analyze(wnd, s: s, sym: sym, cfg: cfg);
    if (sg.atr <= 0) continue;
    final d = sg.score >= 0 ? 1 : -1;
    final en = c[i].close;
    final risk = _slMult * sg.atr;
    final sl = en - d * risk;
    final tp = en + d * _rr * risk;
    var exit = -1;
    var won = false;
    for (var j = i + 1; j < n && j <= i + _hold; j++) {
      final hitSl = d > 0 ? c[j].low <= sl : c[j].high >= sl;
      final hitTp = d > 0 ? c[j].high >= tp : c[j].low <= tp;
      if (hitSl) {
        exit = j;
        break;
      }
      if (hitTp) {
        exit = j;
        won = true;
        break;
      }
    }
    if (exit < 0) continue;
    cand.add(_Cand(i, exit, (won ? _rr : -1.0) - 0.05, _passes(wnd, d)));
  }

  // صفقات دون تداخل، كما في المحرك
  List<_Cand> pick(bool onlyOk) {
    final out = <_Cand>[];
    var last = -1;
    for (final x in cand) {
      if (x.i <= last) continue;
      if (onlyOk && !x.ok) continue;
      out.add(x);
      last = x.exit;
    }
    return out;
  }

  final zs = pick(true);
  final bs = pick(false);

  int blockOf(int i) =>
      math.min(_nBlocks - 1, (i - (_win - 1)) * _nBlocks ~/ (n - _win));

  final bN = List<int>.filled(_nBlocks, 0);
  final bSum = List<double>.filled(_nBlocks, 0);
  for (final x in zs) {
    final b = blockOf(x.i);
    bN[b]++;
    bSum[b] += x.r;
  }

  double sumOf(List<_Cand> l) => l.fold(0.0, (a, x) => a + x.r);
  final nZ = zs.length, nB = bs.length;
  final eZ = nZ == 0 ? 0.0 : sumOf(zs) / nZ;
  final eB = nB == 0 ? 0.0 : sumOf(bs) / nB;
  final wZ = zs.where((x) => x.r > 0).length;
  final wB = bs.where((x) => x.r > 0).length;
  final blockE = [
    for (var b = 0; b < _nBlocks; b++) bN[b] == 0 ? 0.0 : bSum[b] / bN[b]
  ];
  final posBlocks = [
    for (var b = 0; b < _nBlocks; b++)
      if (bN[b] > 0 && bSum[b] > 0) 1
  ].length;
  final posSum = bSum.where((v) => v > 0).fold(0.0, (a, v) => a + v);
  final maxBlock = bSum.reduce((a, b) => a > b ? a : b);
  final maxShare = posSum <= 0 ? 1.0 : maxBlock / posSum;

  return ZWalkResult(
    nZ: nZ,
    wZ: wZ,
    nB: nB,
    wB: wB,
    eZ: eZ,
    eB: eB,
    blockN: bN,
    blockE: blockE,
    posBlocks: posBlocks,
    maxShare: maxShare,
  );
}
