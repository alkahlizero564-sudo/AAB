import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/all_indicator.dart';
import 'package:aab/analysis/forecast.dart';
import 'package:aab/analysis/king_indicator.dart';
import 'package:aab/analysis/king_model.dart';
import 'package:aab/analysis/star_indicator.dart';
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

    test('kingRequiredThreshold applies the same ADX gate as buildKing', () {
      expect(kingRequiredThreshold(30, adx: 19.99), equals(kingQ93));
      expect(kingRequiredThreshold(15, adx: 12), equals(kingQ93));
      expect(kingRequiredThreshold(30, adx: 20), equals(kingQ70));
      expect(kingRequiredThreshold(30, adx: double.nan), equals(kingQ70));
      expect(
        kingRequiredThreshold(30, adx: 12, regimeGate: false),
        equals(kingQ70),
      );
      expect(kingRequiredThreshold(7, adx: 12), equals(kingQ93));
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
      final defaultKing = buildKing(bars, mp, top: 70);

      expect(gated.res.signals.length, lessThanOrEqualTo(raw.res.signals.length));
      expect(
        [for (final s in defaultKing.res.signals) (s.i, s.dir)],
        equals([for (final s in gated.res.signals) (s.i, s.dir)]),
      );
      // Confidence map is identical regardless of gating.
      expect(gated.conf, equals(raw.conf));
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
