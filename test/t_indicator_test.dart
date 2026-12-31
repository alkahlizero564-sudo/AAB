import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/t_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('T (Liquidity Sweep & Reclaim) indicator', () {
    test('handles short or flat candle series safely', () {
      expect(buildT(const []).signals, isEmpty);

      final short = [
        for (var i = 0; i < 40; i++) _bar(i, 100, 101, 99, 100.2),
      ];
      expect(buildT(short).signals, isEmpty);

      final flat = [
        for (var i = 0; i < 120; i++) _bar(i, 100, 100, 100, 100),
      ];
      expect(buildT(flat).signals, isEmpty);
    });

    test('is strictly causal (no lookahead / non-repainting)', () {
      final full = _sweepMarket(320);
      final prefix = full.sublist(0, 220);

      final fullRes = buildT(full, includeLastCandle: true);
      final prefixRes = buildT(prefix, includeLastCandle: true);

      final fullPrefixSignals = fullRes.signals
          .where((s) => s.index < prefix.length)
          .toList();
      expect(fullPrefixSignals.length, prefixRes.signals.length);
      for (var i = 0; i < prefixRes.signals.length; i++) {
        expect(fullPrefixSignals[i].index, prefixRes.signals[i].index);
        expect(fullPrefixSignals[i].direction, prefixRes.signals[i].direction);
        expect(fullPrefixSignals[i].entry, prefixRes.signals[i].entry);
        expect(fullPrefixSignals[i].stopLoss, prefixRes.signals[i].stopLoss);
        expect(fullPrefixSignals[i].tp1, prefixRes.signals[i].tp1);
        expect(fullPrefixSignals[i].tp2, prefixRes.signals[i].tp2);
      }
    });

    test('ignores unconfirmed final candle by default', () {
      final bars = _sweepMarket(240);
      final closedOnly = buildT(bars);
      for (final s in closedOnly.signals) {
        expect(s.index, lessThan(bars.length - 1));
      }
    });

    test('emits buy and sell signals with valid SL, TP1 (1R), and TP2 (2R)', () {
      final bars = _sweepMarket(420);
      final res = buildT(bars, includeLastCandle: true);

      expect(res.signals, isNotEmpty);
      final buys = res.signals.where((s) => s.isBuy).toList();
      final sells = res.signals.where((s) => !s.isBuy).toList();
      expect(buys, isNotEmpty);
      expect(sells, isNotEmpty);

      for (final s in res.signals) {
        expect(s.risk, greaterThan(0));
        expect(s.index - s.poolStartIndex, greaterThanOrEqualTo(10));
        if (s.isBuy) {
          expect(s.entry, greaterThan(s.stopLoss));
          expect(s.tp1, closeTo(s.entry + s.risk, 1e-9));
          expect(s.tp2, closeTo(s.entry + s.risk * 2.0, 1e-9));
        } else {
          expect(s.stopLoss, greaterThan(s.entry));
          expect(s.tp1, closeTo(s.entry - s.risk, 1e-9));
          expect(s.tp2, closeTo(s.entry - s.risk * 2.0, 1e-9));
        }
      }
    });

    test('keeps T disabled by default and persists its switch', () {
      expect(ChartLayers().t, isFalse);
      final selected = ChartLayers()..t = true;
      final restored = ChartLayers()..fromJson(selected.toJson());
      final copied = selected.copyWith();

      expect(restored.t, isTrue);
      expect(copied.t, isTrue);
      expect(selected.copyWith(t: false).t, isFalse);
      expect(selected.toJson().containsKey('t'), isTrue);
    });
  });
}

Candle _bar(int i, double o, double h, double l, double c) => Candle(
  DateTime.utc(2025, 1, 1).add(Duration(hours: 4 * i)),
  o,
  h,
  l,
  c,
  1000,
);

List<Candle> _sweepMarket(int count) {
  final out = <Candle>[];
  var price = 100.0;
  for (var i = 0; i < count; i++) {
    final inUp = i < count ~/ 2;
    final phase = i % 34;
    final open = price;
    double close;
    double high;
    double low;

    if (inUp) {
      if (phase < 10) {
        close = open + 0.70;
      } else if (phase <= 13) {
        close = open - 0.35;
      } else if (phase == 14) {
        close = open - 0.15;
        low = close - 0.55;
        high = open + 0.15;
        out.add(_bar(i, open, high, low, close));
        price = close;
        continue;
      } else if (phase <= 24) {
        close = open + 0.55;
      } else if (phase < 31) {
        final poolLow = out[i - (phase - 14)].low;
        final target = poolLow + 0.65;
        close = open + (target - open) / (31 - phase + 1);
      } else if (phase == 31) {
        final poolLow = out[i - 17].low;
        low = poolLow - 0.25;
        close = poolLow + 0.85;
        high = close + 0.20;
        out.add(_bar(i, open, high, low, close));
        price = close;
        continue;
      } else {
        close = open + 0.55;
      }
    } else {
      if (phase < 10) {
        close = open - 0.70;
      } else if (phase <= 13) {
        close = open + 0.35;
      } else if (phase == 14) {
        close = open + 0.15;
        high = close + 0.55;
        low = open - 0.15;
        out.add(_bar(i, open, high, low, close));
        price = close;
        continue;
      } else if (phase <= 24) {
        close = open - 0.55;
      } else if (phase < 31) {
        final poolHigh = out[i - (phase - 14)].high;
        final target = poolHigh - 0.65;
        close = open + (target - open) / (31 - phase + 1);
      } else if (phase == 31) {
        final poolHigh = out[i - 17].high;
        high = poolHigh + 0.25;
        close = poolHigh - 0.85;
        low = close - 0.20;
        out.add(_bar(i, open, high, low, close));
        price = close;
        continue;
      } else {
        close = open - 0.55;
      }
    }
    high = math.max(open, close) + 0.20;
    low = math.min(open, close) - 0.20;
    out.add(_bar(i, open, high, low, close));
    price = close;
  }
  return out;
}
