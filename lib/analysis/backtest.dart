import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import '../models.dart';
import '../services/market_data_service.dart';
import '../services/settings_service.dart';
import 'indicators.dart';
import 'za_indicator.dart';
import 'rsi_grade.dart';
import 'signal_engine.dart';

class BtRequest {
  final List<Candle> candles;
  final List<Candle> htf;
  final MarketSymbol sym;
  final AppSettings settings;
  final EngineConfig cfg;
  final String tf;
  final int maxHold; // max candles a trade can stay open
  final double costR; // spread/commission per trade, in R
  final bool zaMode;
  final bool rsiMode, rsiCutler;
  final int rsiPeriod;
  const BtRequest(
    this.candles,
    this.htf,
    this.sym,
    this.settings,
    this.cfg,
    this.tf, {
    this.maxHold = 100,
    this.costR = 0.05,
    this.zaMode = false,
    this.rsiMode = false,
    this.rsiCutler = false,
    this.rsiPeriod = 14,
  });
}

class ModelStats {
  final String name;
  final int trades, wins;
  final double winRate, avgR, profitFactor, totalR, maxDD;
  final int maxLossStreak;
  const ModelStats(
    this.name,
    this.trades,
    this.wins,
    this.winRate,
    this.avgR,
    this.profitFactor,
    this.totalR,
    this.maxDD,
    this.maxLossStreak,
  );
}

class IndStat {
  final String name;
  final int nAgree, nOther;
  final double rAgree, rOther;
  const IndStat(this.name, this.nAgree, this.nOther, this.rAgree, this.rOther);
  double get edge => rAgree - rOther;
}

class BtResult {
  final int bars, trades;
  final DateTime from, to;
  final List<ModelStats> models; // TP1 / TP2 / TP3 exits
  final List<ModelStats> byGrade; // TP2 model
  final List<ModelStats> byDir; // TP2 model
  final List<IndStat> inds;
  final BtResult? inSample;
  final BtResult? outOfSample;
  final String? variant;
  const BtResult(
    this.bars,
    this.trades,
    this.from,
    this.to,
    this.models,
    this.byGrade,
    this.byDir,
    this.inds, {
    this.inSample,
    this.outOfSample,
    this.variant,
  });
}

class _Trade {
  final bool buy;
  final String grade;
  final List<double> rs; // R result for TP1 / TP2 / TP3 exit models
  final Map<String, int> votes; // +1 = indicator agreed with the trade
  _Trade(this.buy, this.grade, this.rs, this.votes);
}

ModelStats _stats(String name, List<double> rs) {
  final n = rs.length;
  var wins = 0, streak = 0, maxStreak = 0;
  double sw = 0, sl = 0, tot = 0, eq = 0, peak = 0, dd = 0;
  for (final r in rs) {
    tot += r;
    if (r > 0) {
      wins++;
      sw += r;
      streak = 0;
    } else {
      sl += -r;
      streak++;
      maxStreak = math.max(maxStreak, streak);
    }
    eq += r;
    peak = math.max(peak, eq);
    dd = math.max(dd, peak - eq);
  }
  final pf = sl == 0 ? (sw > 0 ? 99.0 : 0.0) : sw / sl;
  return ModelStats(
    name,
    n,
    wins,
    n == 0 ? 0 : wins / n,
    n == 0 ? 0 : tot / n,
    pf,
    tot,
    dd,
    maxStreak,
  );
}

/// Replays the live engine candle by candle (no look-ahead): the signal is
/// computed on closed candles up to i, the entry is the NEXT candle's open.
/// If SL and a TP are touched inside the same candle, SL is assumed first.
/// Targets follow the signal's own TP1/TP2/TP3 (expressed in R), so any
/// capping done by the engine (e.g. at the nearest obstacle) is tested too.
BtResult runBacktest(BtRequest r, void Function(double) progress) {
  const win = 260;
  final c = r.candles;
  final n = c.length;
  final rrDefault = [r.settings.rr1, r.settings.rr2, r.settings.rr3];
  final htfSecs =
      MarketDataService.tfMinutes[MarketDataService.higherTf[r.tf]!]! * 60;
  final trades = <_Trade>[];
  var i = win - 1, hp = 0;
  while (i < n - 2) {
    if (i % 25 == 0) progress(i / n);
    while (hp < r.htf.length && r.htf[hp].ts + htfSecs <= c[i].ts) {
      hp++;
    }
    final htfSlice = hp >= 55 ? r.htf.sublist(math.max(0, hp - 120), hp) : null;
    final sig = SignalEngine.analyze(
      c.sublist(i - win + 1, i + 1),
      htf: htfSlice,
      s: r.settings,
      sym: r.sym,
      cfg: r.cfg,
    );
    if (sig.direction == Direction.neutral) {
      i++;
      continue;
    }
    final buy = sig.direction == Direction.buy;
    final sg = buy ? 1 : -1;
    final entry = c[i + 1].open;
    final sl = sig.stopLoss + (entry - sig.entry);
    final risk = (entry - sl).abs();
    if (risk <= 0 || (buy ? sl >= entry : sl <= entry)) {
      i++;
      continue;
    }

    // R-multiples of the signal's targets (fallback to the settings' RR)
    final sigRisk = (sig.entry - sig.stopLoss).abs();
    final sigTps = [sig.tp1, sig.tp2, sig.tp3];
    final rr = List<double>.generate(3, (k) {
      if (sigRisk <= 0) return rrDefault[k];
      final m = (sigTps[k] - sig.entry).abs() / sigRisk;
      return m >= 0.1 ? m : rrDefault[k];
    });

    final tps = [for (final m in rr) entry + sg * risk * m];
    int? slHit;
    final tpHit = <int?>[null, null, null];
    var last = i + 1;
    for (var j = i + 1; j < n && j <= i + r.maxHold; j++) {
      last = j;
      final hi = c[j].high, lo = c[j].low;
      if (buy ? lo <= sl : hi >= sl) {
        slHit = j;
        break;
      }
      for (var k = 0; k < 3; k++) {
        if (tpHit[k] == null && (buy ? hi >= tps[k] : lo <= tps[k]))
          tpHit[k] = j;
      }
      if (tpHit[2] != null) break;
    }
    final rs = List<double>.filled(3, 0);
    for (var k = 0; k < 3; k++) {
      if (tpHit[k] != null) {
        rs[k] = rr[k];
      } else if (slHit != null) {
        rs[k] = -1;
      } else {
        final mtm = (c[last].close - entry) * sg / risk;
        rs[k] = mtm.clamp(-1.0, rr[k]).toDouble();
      }
      rs[k] -= r.costR;
    }
    trades.add(
      _Trade(buy, sig.grade, rs, {
        for (final v in sig.votes) v.name: v.vote * sg,
      }),
    );
    i = last + 1;
  }
  progress(1);

  final models = [
    _stats('خروج عند TP1', [for (final t in trades) t.rs[0]]),
    _stats('خروج عند TP2', [for (final t in trades) t.rs[1]]),
    _stats('خروج عند TP3', [for (final t in trades) t.rs[2]]),
  ];
  final byGrade = <ModelStats>[];
  for (final g in ['A', 'B', 'C']) {
    final list = [
      for (final t in trades)
        if (t.grade == g) t.rs[1],
    ];
    if (list.isNotEmpty) byGrade.add(_stats('درجة $g', list));
  }
  final byDir = <ModelStats>[];
  final buys = [
    for (final t in trades)
      if (t.buy) t.rs[1],
  ];
  final sells = [
    for (final t in trades)
      if (!t.buy) t.rs[1],
  ];
  if (buys.isNotEmpty) byDir.add(_stats('شراء', buys));
  if (sells.isNotEmpty) byDir.add(_stats('بيع', sells));

  final names = <String>{};
  for (final t in trades) {
    names.addAll(t.votes.keys);
  }
  final inds = <IndStat>[];
  for (final name in names) {
    double sa = 0, so = 0;
    var na = 0, no = 0;
    for (final t in trades) {
      if (t.votes[name] == 1) {
        na++;
        sa += t.rs[1];
      } else {
        no++;
        so += t.rs[1];
      }
    }
    // need a reasonable sample, otherwise the "edge" is just noise
    if (na >= 30 && no >= 30) {
      inds.add(IndStat(name, na, no, sa / na, so / no));
    }
  }
  inds.sort((a, b) => b.edge.compareTo(a.edge));

  return BtResult(
    n,
    trades.length,
    c.first.time,
    c.last.time,
    models,
    byGrade,
    byDir,
    inds,
  );
}

/// ZA replay: القرار على شمعة مغلقة، والدخول عند افتتاح الشمعة التالية.
/// تُحجز آخر شمعة كغير مكتملة، ويُعرض اختبار زمني مستقل على آخر 30% من البيانات.
BtResult runZaBacktest(BtRequest r, void Function(double) progress) {
  final c = r.candles;
  if (c.length < 100) {
    return _runZaCore(r, 40, c.length - 3, c.length - 2, (p) => progress(p));
  }
  final lastClosed = c.length - 2;
  final split = math.max(40, (c.length * 0.70).floor()).toInt();
  final full = _runZaCore(
    r,
    40,
    lastClosed - 1,
    lastClosed,
    (p) => progress(p * 0.25),
  );
  final train = _runZaCore(
    r,
    40,
    split - 2,
    split - 1,
    (p) => progress(0.25 + p * 0.35),
  );
  final test = _runZaCore(
    r,
    split,
    lastClosed - 1,
    lastClosed,
    (p) => progress(0.60 + p * 0.40),
  );
  progress(1);
  final profile = zaProfileForTimeframe(r.tf);
  final label =
      'ZA الثابت: EMA${profile.triggerEmaPeriod}/EMA${profile.directionEmaPeriod} • PVT=0';
  return BtResult(
    full.bars,
    full.trades,
    full.from,
    full.to,
    full.models,
    full.byGrade,
    full.byDir,
    full.inds,
    inSample: train,
    outOfSample: test,
    variant: label,
  );
}

/// تُستخدم قواعد التأكيد والتداول نفسها للنسختين؛ يتغير حساب RSI وفترته فقط.
BtResult runRsiBacktest(BtRequest r, void Function(double) progress) {
  final c = r.candles;
  if (c.length < 100) {
    return _runRsiCore(r, r.rsiPeriod + 3, c.length - 3, c.length - 2, progress);
  }
  final lastClosed = c.length - 2;
  final split = math.max(r.rsiPeriod + 5, (c.length * 0.70).floor()).toInt();
  final full = _runRsiCore(
    r,
    r.rsiPeriod + 3,
    lastClosed - 1,
    lastClosed,
    (p) => progress(p * 0.25),
  );
  final train = _runRsiCore(
    r,
    r.rsiPeriod + 3,
    split - 2,
    split - 1,
    (p) => progress(0.25 + p * 0.35),
  );
  final test = _runRsiCore(
    r,
    split,
    lastClosed - 1,
    lastClosed,
    (p) => progress(0.60 + p * 0.40),
  );
  progress(1);
  final label = r.rsiCutler
      ? 'RSI سريع Cutler (${r.rsiPeriod})'
      : 'RSI تقليدي Wilder (${r.rsiPeriod})';
  return BtResult(
    full.bars,
    full.trades,
    full.from,
    full.to,
    full.models,
    full.byGrade,
    full.byDir,
    full.inds,
    inSample: train,
    outOfSample: test,
    variant: label,
  );
}

BtResult _runRsiCore(
  BtRequest r,
  int firstSignal,
  int lastSignal,
  int tradeEndIndex,
  void Function(double) progress,
) {
  final c = r.candles;
  final lastClosed = math.min(c.length - 2, tradeEndIndex).toInt();
  final first = math.max(r.rsiPeriod + 3, firstSignal).toInt();
  final endSignal = math.min(lastSignal, lastClosed - 1).toInt();
  final values = rsiValues(c, period: r.rsiPeriod, cutler: r.rsiCutler);
  final marks = <(int, ChartMark)>[];
  var lastMark = -100000;
  if (first <= endSignal) {
    for (var i = first; i <= endSignal; i++) {
      if (i % 25 == 0) progress((i - first + 1) / (endSignal - first + 1));
      final mark = rsiGradeAt(c, values, i, prefix: '');
      if (mark == null || i - lastMark < 4) continue;
      marks.add((i, mark));
      lastMark = i;
    }
  }

  final trades = <_Trade>[];
  var busyUntil = -1;
  for (final (i, mark) in marks) {
    if (i <= busyUntil || i + 1 > lastClosed) continue;
    final historyFrom = math.max(0, i - 180).toInt();
    final history = c.sublist(historyFrom, i);
    final atrSeries = atr(history, 14);
    final atrNow = atrSeries.isEmpty ? double.nan : atrSeries.last;
    if (!atrNow.isFinite || atrNow <= 0) continue;

    final bias = mark.bias;
    final entry = c[i + 1].open;
    final stop = bias > 0
        ? c[i].low - 0.1 * atrNow
        : c[i].high + 0.1 * atrNow;
    final risk = (entry - stop).abs();
    if (!risk.isFinite ||
        risk <= 0 ||
        risk > 3 * atrNow ||
        (bias > 0 ? stop >= entry : stop <= entry)) {
      continue;
    }

    const targetR = 1.5;
    final target = entry + bias * targetR * risk;
    final maxExit = math.min(lastClosed, i + r.maxHold).toInt();
    var exitIndex = maxExit;
    double? resultR;
    for (var j = i + 1; j <= maxExit; j++) {
      final stopHit = bias > 0 ? c[j].low <= stop : c[j].high >= stop;
      final targetHit = bias > 0 ? c[j].high >= target : c[j].low <= target;
      if (stopHit) {
        resultR = -1.0; // الوقف أولاً عند لمس الوقف والهدف في الشمعة نفسها.
        exitIndex = j;
        break;
      }
      if (targetHit) {
        resultR = targetR;
        exitIndex = j;
        break;
      }
    }
    final grossR = resultR ??
        ((c[exitIndex].close - entry) * bias / risk)
            .clamp(-1.0, targetR)
            .toDouble();
    final netR = grossR - r.costR;
    trades.add(_Trade(bias > 0, mark.text, [netR, netR, netR], const {}));
    busyUntil = exitIndex;
  }
  progress(1);

  final rs = [for (final t in trades) t.rs[1]];
  final byGrade = <ModelStats>[];
  for (final g in ['A', 'B', 'C', 'D', 'E']) {
    final list = [for (final t in trades) if (t.grade == g) t.rs[1]];
    if (list.isNotEmpty) byGrade.add(_stats('درجة $g', list));
  }
  final buys = [for (final t in trades) if (t.buy) t.rs[1]];
  final sells = [for (final t in trades) if (!t.buy) t.rs[1]];
  final safeFirst = first.clamp(0, c.length - 1).toInt();
  final safeLast = lastClosed.clamp(0, c.length - 1).toInt();
  return BtResult(
    math.max(0, safeLast - safeFirst + 1).toInt(),
    trades.length,
    c[safeFirst].time,
    c[safeLast].time,
    [_stats('هدف ثابت 1.5R', rs)],
    byGrade,
    [
      if (buys.isNotEmpty) _stats('شراء', buys),
      if (sells.isNotEmpty) _stats('بيع', sells),
    ],
    const [],
  );
}

BtResult _runZaCore(
  BtRequest r,
  int firstSignal,
  int lastSignal,
  int tradeEndIndex,
  void Function(double) progress,
) {
  final c = r.candles;
  final lastClosed = math.min(c.length - 2, tradeEndIndex).toInt();
  final first = math.max(40, firstSignal).toInt();
  final endSignal = math.min(lastSignal, lastClosed - 1).toInt();
  final marks = <(int, int)>[];
  var lastMark = -100000;
  final profile = zaProfileForTimeframe(r.tf);
  final signalModel = buildZaSignalModel(c, timeframe: r.tf);
  if (first <= endSignal) {
    for (var i = first; i <= endSignal; i++) {
      if (i % 25 == 0) progress((i - first + 1) / (endSignal - first + 1));
      final bias = zaSignalAt(
        c,
        i,
        timeframe: r.tf,
        signalModel: signalModel,
      );
      if (bias == 0 || i - lastMark < profile.signalGap) continue;
      marks.add((i, bias));
      lastMark = i;
    }
  }

  final rs = <double>[];
  final buys = <double>[];
  final sells = <double>[];
  var busyUntil = -1;
  for (final (i, bias) in marks) {
    if (i <= busyUntil || i + 1 > lastClosed) continue;
    final historyFrom = math.max(0, i - profile.atrPeriod - 1).toInt();
    final history = c.sublist(historyFrom, i);
    final atrSeries = atr(history, profile.atrPeriod);
    final atrNow = atrSeries.isEmpty ? double.nan : atrSeries.last;
    if (!atrNow.isFinite || atrNow <= 0) continue;

    final entry = c[i + 1].open;
    final stop = bias > 0 ? c[i].low - 0.1 * atrNow : c[i].high + 0.1 * atrNow;
    final risk = (entry - stop).abs();
    if (!risk.isFinite ||
        risk <= 0 ||
        risk > 3 * atrNow ||
        (bias > 0 ? stop >= entry : stop <= entry)) {
      continue;
    }

    const targetR = 1.5;
    final target = entry + bias * targetR * risk;
    final maxHold = r.tf == '4h' ? profile.maxHold : r.maxHold;
    final maxExit = math.min(lastClosed, i + maxHold).toInt();
    var exitIndex = maxExit;
    double? resultR;
    for (var j = i + 1; j <= maxExit; j++) {
      final stopHit = bias > 0 ? c[j].low <= stop : c[j].high >= stop;
      final targetHit = bias > 0 ? c[j].high >= target : c[j].low <= target;
      if (stopHit) {
        resultR =
            -1.0; // إذا لمس الوقف والهدف في الشمعة نفسها، نفترض الوقف أولاً.
        exitIndex = j;
        break;
      }
      if (targetHit) {
        resultR = targetR;
        exitIndex = j;
        break;
      }
    }
    final grossR =
        resultR ??
        ((c[exitIndex].close - entry) * bias / risk)
            .clamp(-1.0, targetR)
            .toDouble();
    final netR = grossR - r.costR;
    rs.add(netR);
    (bias > 0 ? buys : sells).add(netR);
    busyUntil = exitIndex;
  }
  progress(1);

  final safeFirst = first.clamp(0, c.length - 1).toInt();
  final safeLast = lastClosed.clamp(0, c.length - 1).toInt();
  final bars = math.max(0, safeLast - safeFirst + 1).toInt();
  return BtResult(
    bars,
    rs.length,
    c[safeFirst].time,
    c[safeLast].time,
    [_stats('هدف ثابت 1.5R', rs)],
    const [],
    [
      if (buys.isNotEmpty) _stats('شراء', buys),
      if (sells.isNotEmpty) _stats('بيع', sells),
    ],
    const [],
  );
}

class BtRunner {
  static Future<BtResult> run(
    BtRequest req,
    void Function(double) onProgress,
  ) async {
    final rp = ReceivePort();
    final iso = await Isolate.spawn(_entry, [rp.sendPort, req]);
    final done = Completer<BtResult>();
    rp.listen((m) {
      if (m is double) {
        onProgress(m);
      } else if (m is BtResult) {
        if (!done.isCompleted) done.complete(m);
        rp.close();
        iso.kill();
      } else if (m is String) {
        if (!done.isCompleted) done.completeError(Exception(m));
        rp.close();
        iso.kill();
      }
    });
    return done.future;
  }
}

void _entry(List args) {
  final sp = args[0] as SendPort;
  final req = args[1] as BtRequest;
  try {
    if (req.zaMode) {
      sp.send(runZaBacktest(req, (p) => sp.send(p)));
    } else if (req.rsiMode) {
      sp.send(runRsiBacktest(req, (p) => sp.send(p)));
    } else {
      sp.send(runBacktest(req, (p) => sp.send(p)));
    }
  } catch (e) {
    sp.send('$e');
  }
}
