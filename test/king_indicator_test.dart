import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/alka.dart';
import 'package:aab/analysis/all_indicator.dart';
import 'package:aab/analysis/forecast.dart';
import 'package:aab/analysis/king_indicator.dart';
import 'package:aab/analysis/king_model.dart';
import 'package:aab/analysis/sm_indicator.dart';
import 'package:aab/analysis/star_indicator.dart';
import 'package:aab/analysis/zero_one.dart';
import 'package:aab/models.dart';

void main() {
  group('King indicator', () {
    test('returns KingResult.empty when fewer than 260 candles are given', () {
      final bars = _candles(const Duration(hours: 4), count: 259);
      const mp = AllResult([], [], [], [], 'Mp');
      final king = buildKing(bars, mp);

      expect(king.conf, isEmpty);
      expect(king.res.signals, isEmpty);
      expect(king.res.pending, isEmpty);
      expect(king.eval, isNull);
    });

    test('kingThreshold supports 7, 15, 30, 50, and 70 tiers', () {
      expect(kingThreshold(7), equals(kingQ93));
      expect(kingThreshold(15), equals(kingQ85));
      expect(kingThreshold(30), equals(kingQ70));
      expect(kingThreshold(50), equals(kingQ50));
      expect(kingThreshold(70), equals(kingQ30));
    });

    test('kingStars classifies confidence boundaries correctly', () {
      expect(kingStars(kingQ70 - 1e-6), equals(0));
      expect(kingStars(kingQ70), equals(1));
      expect(kingStars(kingQ85 - 1e-6), equals(1));
      expect(kingStars(kingQ85), equals(2));
      expect(kingStars(kingQ93 - 1e-6), equals(2));
      expect(kingStars(kingQ93), equals(3));
    });

    test('KingCtx.extra uses finite safe defaults when ATR is zero or NaN', () {
      final bars = _candles(const Duration(hours: 4), count: 300);
      final sc = KingScorer(bars);
      const emptyAll = AllResult([], [], [], [], 'empty');
      final stars = buildStar(bars, emptyAll);
      final ctx = KingCtx(bars, stars, emptyAll, emptyAll);

      // Force zero ATR on bar 250 to verify division-by-zero safety.
      sc.at[250] = 0.0;
      final extra = ctx.extra(sc, 250, 1, 'Alka');
      expect(extra.length, equals(13));
      expect(extra.every((v) => v.isFinite), isTrue);

      // Force NaN ATR on bar 251.
      sc.at[251] = double.nan;
      final extraNan = ctx.extra(sc, 251, -1, 'AAB');
      expect(extraNan.length, equals(13));
      expect(extraNan.every((v) => v.isFinite), isTrue);
    });

    test('KingCtx.extra binary search matches linear pivot scan exactly', () {
      final bars = _candles(const Duration(hours: 4), count: 360);
      final sc = KingScorer(bars);
      const emptyAll = AllResult([], [], [], [], 'empty');
      final stars = buildStar(bars, emptyAll);
      final ctx = KingCtx(bars, stars, emptyAll, emptyAll);

      for (final idx in [220, 260, 310, 355]) {
        for (final dir in [1, -1]) {
          final got = ctx.extra(sc, idx, dir, 'Alka');
          final a = (sc.at[idx].isFinite && sc.at[idx] > 0) ? sc.at[idx] : 1.0;
          final px = bars[idx].close;
          var behind = 10.0;
          var ahead = 10.0;
          for (final (lv, j) in ctx.piv) {
            if (j < idx - 300 || j + 3 > idx) continue;
            final dd = (px - lv) * dir / a;
            if (dd >= 0) {
              behind = math.min(behind, dd);
            } else {
              ahead = math.min(ahead, -dd);
            }
          }
          expect(got[9], closeTo((behind * 10000).roundToDouble() / 10000, 1e-9));
          expect(got[10], closeTo((ahead * 10000).roundToDouble() / 10000, 1e-9));
        }
      }
    });

    test('KingEval memoizes scores and returns finite probabilities', () {
      final bars = _candles(const Duration(hours: 4), count: 300);
      final sc = KingScorer(bars);
      const emptyAll = AllResult([], [], [], [], 'empty');
      final stars = buildStar(bars, emptyAll);
      final ctx = KingCtx(bars, stars, emptyAll, emptyAll);
      final eval = KingEval(sc, ctx);

      final p1 = eval.score(250, 1, bars[250].close, bars[250].close - 2.0, 'Alka');
      final p2 = eval.score(250, 1, bars[250].close, bars[250].close - 2.0, 'Alka');

      expect(p1.isFinite, isTrue);
      expect(p1, inInclusiveRange(0.0, 1.0));
      expect(p2, equals(p1));
    });

    test('buildKing regimeGate is enabled by default and never expands signal set', () {
      final bars = _candles(const Duration(hours: 4), count: 320);
      final sigs = [
        for (var i = 220; i < 310; i += 5)
          PastSignal(
            i,
            i.isEven ? 1 : -1,
            bars[i].close,
            bars[i].close - (i.isEven ? 2.0 : -2.0),
            bars[i].close + (i.isEven ? 2.0 : -2.0),
            bars[i].close + (i.isEven ? 4.0 : -4.0),
            1,
            i + 3,
            'test',
            false,
          ),
      ];
      final srcs = List<String>.filled(sigs.length, 'Alka');
      final mp = AllResult(sigs, srcs, const [], const [], 'Mp');

      final raw = buildKing(bars, mp, top: 70, regimeGate: false);
      final gated = buildKing(bars, mp, top: 70, regimeGate: true);

      expect(gated.res.signals.length, lessThanOrEqualTo(raw.res.signals.length));
      // Confidence map is identical regardless of gating.
      expect(gated.conf, equals(raw.conf));
    });

    test('kingTrendVotes uses EPRO position + 3-bar slope + HTF with fallback', () {
      final x = List<double>.filled(54, 0.0);
      x[32] = 1.0;
      expect(kingTrendVotes(x, close: 105, epro: 102, eproPrev3: 100, dir: 1), equals(3));
      expect(kingTrendVotes(x, close: 105, epro: 102, eproPrev3: 103, dir: 1), equals(2));
      expect(kingTrendVotes(x, close: 95, epro: 98, eproPrev3: 100, dir: -1), equals(3));
      // Fallback to EMA200 + HTF + SM ribbon when EPRO is NaN.
      x[9] = 0.5;
      x[11] = 1.0;
      expect(kingTrendVotes(x), equals(3));
      expect(kingTrendVotes(const [1.0, 2.0]), equals(0));
    });

    test('kingAdaptivePass and kingAdaptiveStars enforce EPRO confluence and ADX rules', () {
      expect(kingAdaptivePass(0.90, 2, 35), isFalse);
      expect(kingAdaptivePass(kingQ30, 3, 25), isTrue);
      expect(kingAdaptivePass(kingQ30, 3, 15), isFalse);
      expect(kingAdaptivePass(kingQ70, 3, 15), isTrue);
      expect(kingAdaptivePass(double.nan, 3, 35), isFalse);

      expect(kingAdaptiveStars(0.95, 2, 40), equals(0));
      expect(kingAdaptiveStars(kingQ30, 3, 25), equals(1));
      expect(kingAdaptiveStars(kingQ50, 3, 15), equals(2));
      expect(kingAdaptiveStars(kingQ70, 3, 25), equals(3));
    });

    test('adaptive EPRO King beats classic top-30% on real out-of-sample BTC/ETH/BNB/SOL 4H data', () {
      List<Candle> loadCsv(String path) {
        final lines = File(path).readAsLinesSync();
        return [
          for (var i = 1; i < lines.length; i++)
            if (lines[i].trim().isNotEmpty)
              () {
                final p = lines[i].trim().split(',');
                return Candle(
                  DateTime.parse(p[0]),
                  double.parse(p[1]),
                  double.parse(p[2]),
                  double.parse(p[3]),
                  double.parse(p[4]),
                  double.parse(p[5]),
                );
              }(),
        ];
      }

      (int n, double wr, double pf, double sumR) stats(List<PastSignal> sigs) {
        final closed = sigs.where((s) => s.exitI >= 0).toList();
        if (closed.isEmpty) return (0, 0, 0, 0);
        final wins = closed.where((s) => s.result > 0).length;
        double gw = 0, gl = 0;
        for (final s in closed) {
          final r = s.result >= 2 ? 1.5 : (s.result == 1 ? 1.0 : (s.result < 0 ? -1.0 : 0.0));
          if (r > 0) gw += r;
          if (r < 0) gl -= r;
        }
        return (closed.length, wins / closed.length * 100, gl > 0 ? gw / gl : 99, gw - gl);
      }

      final datasets = [
        ('docs/research/aor_backtest/data/BTCUSDT_4h.csv', const MarketSymbol('BTC/USDT', 'Bitcoin', 'crypto', 'BINANCE:BTCUSDT', 2, false)),
        ('docs/research/aor_backtest/data/ETHUSDT_4h.csv', const MarketSymbol('ETH/USDT', 'Ethereum', 'crypto', 'BINANCE:ETHUSDT', 2, false)),
        ('docs/research/aor_backtest/data/BNBUSDT_4h.csv', const MarketSymbol('BNB/USDT', 'BNB', 'crypto', 'BINANCE:BNBUSDT', 2, false)),
        ('docs/research/aor_backtest/data/SOLUSDT_4h.csv', const MarketSymbol('SOL/USDT', 'Solana', 'crypto', 'BINANCE:SOLUSDT', 2, false)),
      ];

      final classicSigs = <PastSignal>[];
      final adaptiveSigs = <PastSignal>[];
      final star3Sigs = <PastSignal>[];

      for (final (path, sym) in datasets) {
        if (!File(path).existsSync()) continue;
        final c = loadCsv(path);
        final hist = c.length;
        final fc = buildForecast(c, rr1: 1.0, rr2: 2.0, history: hist);
        final ak = buildAlka(c, rr1: 1.0, rr2: 2.0, sym: sym, history: hist);
        final z = buildZeroOne(c, rr1: 1.0, rr2: 2.0, sym: sym, history: hist);
        final mp = combineAll(c, fc.signals, fc.pending, ak.signals, ak.pending, zero: z.signals, zeroPending: z.pending, tag: 'Mp');
        final st = buildStar(c, mp);
        final sm = buildSm(c, mp, stars: st);
        final km = buildKm(c, sm);

        final kClassic = buildKing(c, mp, top: 30, stars: st, sm: sm, km: km, regimeGate: false, adaptive: false);
        final kAdaptive = buildKing(c, mp, top: 30, stars: st, sm: sm, km: km, adaptive: true);

        for (final s in kAdaptive.res.signals) {
          expect(kAdaptive.trendVotes(s.i, s.dir), equals(3));
          final stars = kAdaptive.stars(s.i, s.dir);
          expect(stars, inInclusiveRange(1, 3));
          if (stars == 3) star3Sigs.add(s);
        }

        classicSigs.addAll(kClassic.res.signals);
        adaptiveSigs.addAll(kAdaptive.res.signals);
      }

      if (classicSigs.isNotEmpty) {
        final cs = stats(classicSigs);
        final ad = stats(adaptiveSigs);
        final s3 = stats(star3Sigs);
        // ignore: avoid_print
        print('MERGED_CLASSIC  n=${cs.$1} WR=${cs.$2.toStringAsFixed(1)}% PF=${cs.$3.toStringAsFixed(2)} sumR=+${cs.$4.toStringAsFixed(1)}');
        // ignore: avoid_print
        print('MERGED_ADAPTIVE n=${ad.$1} WR=${ad.$2.toStringAsFixed(1)}% PF=${ad.$3.toStringAsFixed(2)} sumR=+${ad.$4.toStringAsFixed(1)}');
        // ignore: avoid_print
        print('MERGED_STAR_3   n=${s3.$1} WR=${s3.$2.toStringAsFixed(1)}% PF=${s3.$3.toStringAsFixed(2)} sumR=+${s3.$4.toStringAsFixed(1)}');

        expect(ad.$2, greaterThan(cs.$2));
        expect(ad.$3, greaterThan(cs.$3));
        expect(ad.$4, greaterThan(cs.$4));
        expect(s3.$2, greaterThan(ad.$2));
      }
    });
  });
}

List<Candle> _candles(Duration step, {int count = 300}) {
  final start = DateTime.utc(2026, 1, 1);
  var price = 100.0;
  return List<Candle>.generate(count, (i) {
    final wave = math.sin(i / 8.0) * 3.2 + math.cos(i / 19.0) * 2.1;
    final open = price;
    final close = math.max(10.0, 100.0 + wave + (i * 0.05));
    final high = math.max(open, close) + 1.2 + (i % 5) * 0.15;
    final low = math.min(open, close) - 1.2 - (i % 4) * 0.12;
    price = close;
    return Candle(
      start.add(step * i),
      open,
      high,
      low,
      close,
      1000.0 + (i % 9) * 150.0,
    );
  });
}
