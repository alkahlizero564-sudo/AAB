import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/kae_indicator.dart';
import 'package:aab/models.dart';

void main() {
  group('KAE (Kinetic Absorption & Expansion) indicator', () {
    test('handles short or flat candle series safely', () {
      expect(computeKae(const []).signals, isEmpty);

      final short = List.generate(20, (i) => _bar(i, 100, 101, 99, 100.2));
      expect(computeKae(short).signals, isEmpty);

      final flat = List.generate(80, (i) => _bar(i, 100, 100, 100, 100, vol: 0));
      final flatRes = computeKae(flat);
      expect(flatRes.signals, isEmpty);
    });

    test('keeps score bounded within [-100, 100] and finite after warmup', () {
      final candles = _trendThenBreakout(bullish: true);
      final res = computeKae(candles);

      for (var i = 0; i < res.score.length; i++) {
        final s = res.score[i];
        if (!s.isNaN) {
          expect(s, inInclusiveRange(-100.0, 100.0));
        }
      }
      expect(res.score.last.isFinite, isTrue);
      expect(res.trigger.last.isFinite, isTrue);
      expect(res.compressionRatio.last.isFinite, isTrue);
    });

    test('is strictly causal (no lookahead / non-repainting)', () {
      final full = _multiRegimeMarket(260, seed: 42);
      final prefix = full.sublist(0, 180);

      final resFull = computeKae(full, includeLastCandle: true);
      final resPrefix = computeKae(prefix, includeLastCandle: true);

      for (var i = 0; i < prefix.length; i++) {
        if (resPrefix.score[i].isNaN) {
          expect(resFull.score[i].isNaN, isTrue);
        } else {
          expect(resFull.score[i], closeTo(resPrefix.score[i], 1e-12));
        }
      }

      final prefixSignals = resPrefix.signals;
      final fullSignalsUpTo179 =
          resFull.signals.where((s) => s.index < prefix.length).toList();
      expect(fullSignalsUpTo179.length, prefixSignals.length);
      for (var i = 0; i < prefixSignals.length; i++) {
        expect(fullSignalsUpTo179[i].index, prefixSignals[i].index);
        expect(fullSignalsUpTo179[i].direction, prefixSignals[i].direction);
        expect(fullSignalsUpTo179[i].entry, prefixSignals[i].entry);
      }
    });

    test('emits bullish signal on compression-to-expansion upward breakout', () {
      final candles = _trendThenBreakout(bullish: true);
      final res = computeKae(candles, includeLastCandle: true);

      final buys = res.signals.where((s) => s.isBuy).toList();
      expect(buys, isNotEmpty);
      final sig = buys.last;
      expect(sig.score, greaterThanOrEqualTo(15.0));
      expect(sig.kinetic, greaterThan(0));
      expect(sig.entry, greaterThan(sig.stopLoss));
      expect(sig.tp1, greaterThan(sig.entry));
      expect(sig.tp2, greaterThan(sig.tp1));
    });

    test('emits bearish signal on compression-to-expansion downward breakdown', () {
      final candles = _trendThenBreakout(bullish: false);
      final res = computeKae(candles, includeLastCandle: true);

      final sells = res.signals.where((s) => !s.isBuy).toList();
      expect(sells, isNotEmpty);
      final sig = sells.last;
      expect(sig.score, lessThanOrEqualTo(-15.0));
      expect(sig.kinetic, lessThan(0));
      expect(sig.stopLoss, greaterThan(sig.entry));
      expect(sig.tp1, lessThan(sig.entry));
      expect(sig.tp2, lessThan(sig.tp1));
    });

    test('ignores unconfirmed final candle by default and respects cooldown', () {
      final candles = _multiRegimeMarket(300, seed: 7);
      final resClosed = computeKae(candles, cooldownBars: 8);
      final resLive = computeKae(candles, cooldownBars: 8, includeLastCandle: true);

      for (final s in resClosed.signals) {
        expect(s.index, lessThan(candles.length - 1));
      }
      expect(resLive.signals.length, greaterThanOrEqualTo(resClosed.signals.length));

      for (var i = 1; i < resClosed.signals.length; i++) {
        expect(
          resClosed.signals[i].index - resClosed.signals[i - 1].index,
          greaterThanOrEqualTo(8),
        );
      }
    });

    test('synthetic multi-regime backtest produces valid R-multiples', () {
      final candles = _multiRegimeMarket(600, seed: 99);
      final res = computeKae(candles);

      expect(res.signals, isNotEmpty);

      var wins = 0;
      var losses = 0;
      var totalR = 0.0;

      for (final sig in res.signals) {
        final risk = (sig.entry - sig.stopLoss).abs();
        expect(risk, greaterThan(0));

        var outcomeR = 0.0;
        final end = math.min(candles.length - 1, sig.index + 60);
        for (var j = sig.index + 1; j <= end; j++) {
          final c = candles[j];
          if (sig.isBuy) {
            if (c.low <= sig.stopLoss) {
              outcomeR = -1.0;
              break;
            }
            if (c.high >= sig.tp1) {
              outcomeR = 1.5;
              break;
            }
          } else {
            if (c.high >= sig.stopLoss) {
              outcomeR = -1.0;
              break;
            }
            if (c.low <= sig.tp1) {
              outcomeR = 1.5;
              break;
            }
          }
        }
        if (outcomeR > 0) wins++;
        if (outcomeR < 0) losses++;
        totalR += outcomeR;
      }

      // Print summary for visibility in test output
      // ignore: avoid_print
      print(
        'KAE Synthetic Backtest (600 bars): signals=${res.signals.length}, '
        'wins=$wins, losses=$losses, totalR=${totalR.toStringAsFixed(2)}R',
      );
      expect(wins + losses, greaterThan(0));
    });
  });
}

Candle _bar(
  int index,
  double open,
  double high,
  double low,
  double close, {
  double vol = 1000,
}) {
  return Candle(
    DateTime.utc(2026, 1, 1).add(Duration(hours: index)),
    open,
    high,
    low,
    close,
    vol,
  );
}

List<Candle> _trendThenBreakout({required bool bullish}) {
  final candles = <Candle>[];
  var price = 100.0;
  final dir = bullish ? 1.0 : -1.0;

  // 1. Establish macro trend (60 bars)
  for (var i = 0; i < 60; i++) {
    final open = price;
    final close = price + dir * 0.25 + (i.isEven ? 0.05 : -0.05);
    final high = math.max(open, close) + 0.30;
    final low = math.min(open, close) - 0.30;
    candles.add(_bar(i, open, high, low, close, vol: 1000));
    price = close;
  }

  // 2. Mild pullback & volatility compression (12 bars)
  for (var i = 60; i < 72; i++) {
    final open = price;
    final close = price - dir * 0.12;
    final high = math.max(open, close) + 0.12;
    final low = math.min(open, close) - 0.12;
    candles.add(_bar(i, open, high, low, close, vol: 700));
    price = close;
  }

  // 3. Kinetic expansion breakout (6 bars)
  for (var i = 72; i < 78; i++) {
    final open = price;
    final close = price + dir * 0.95;
    final high = bullish ? close + 0.08 : open + 0.15;
    final low = bullish ? open - 0.15 : close - 0.08;
    candles.add(_bar(i, open, high, low, close, vol: 2400));
    price = close;
  }

  return candles;
}

List<Candle> _multiRegimeMarket(int count, {required int seed}) {
  final rng = math.Random(seed);
  final candles = <Candle>[];
  var price = 100.0;

  for (var i = 0; i < count; i++) {
    final phase = (i ~/ 45) % 4;
    double drift;
    double volScale;
    if (phase == 0) {
      drift = 0.22; // steady uptrend
      volScale = 1.0;
    } else if (phase == 1) {
      drift = 0.0; // compression / range
      volScale = 0.45;
    } else if (phase == 2) {
      drift = -0.24; // downtrend
      volScale = 1.1;
    } else {
      drift = (i % 10 < 5) ? -0.10 : 0.30; // pullback then expansion
      volScale = 1.2;
    }

    final noise = (rng.nextDouble() - 0.5) * 0.8 * volScale;
    final open = price;
    final close = math.max(10.0, open + drift + noise);
    final wickUp = rng.nextDouble() * 0.45 * volScale;
    final wickDn = rng.nextDouble() * 0.45 * volScale;
    final high = math.max(open, close) + wickUp;
    final low = math.min(open, close) - wickDn;
    final vol = 800.0 + rng.nextDouble() * 1400.0 * volScale;

    candles.add(_bar(i, open, high, low, close, vol: vol));
    price = close;
  }

  return candles;
}
