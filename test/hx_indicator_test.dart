import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/epro_indicator.dart';
import 'package:aab/analysis/fr_indicator.dart';
import 'package:aab/analysis/hx_indicator.dart';
import 'package:aab/analysis/indicators.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('HX Dual-Line Crossover indicator (HH + FR + EPRO)', () {
    test('returns NaN/zero outputs when fewer than 35 candles are given', () {
      final bars = _candles(const Duration(hours: 1), count: 34);
      final hx = buildHx(bars);

      expect(hx.redLine.length, equals(34));
      expect(hx.greenLine.length, equals(34));
      expect(hx.signals.length, equals(34));
      expect(hx.redLine.every((v) => v.isNaN), isTrue);
      expect(hx.greenLine.every((v) => v.isNaN), isTrue);
      expect(hx.signals.every((v) => v == 0), isTrue);
    });

    test('computes green (FR+HH) and red (EPRO+HH) lines accurately', () {
      final bars = _candles(const Duration(minutes: 15), count: 160);
      final hx = buildHx(bars);
      final epro = buildEpro(bars, includeLastCandle: true).average;
      final fr = buildFr(bars, includeLastCandle: true).average;
      final hh = hhSeries(bars);

      expect(hx.redLine.last.isFinite, isTrue);
      expect(hx.greenLine.last.isFinite, isTrue);
      expect(
        hx.greenLine.last,
        closeTo(0.70 * fr.last + 0.30 * hh.last, 1e-12),
      );
      expect(
        hx.redLine.last,
        closeTo(0.45 * epro.last + 0.55 * hh.last, 1e-12),
      );
    });

    test('emits BUY when green crosses above red and SELL when green crosses below red', () {
      final bars = _candles(const Duration(hours: 4), count: 240);
      final hx = buildHx(bars);

      expect(hx.signals.any((s) => s == 1), isTrue);
      expect(hx.signals.any((s) => s == -1), isTrue);

      var lastSignal = 0;
      var lastIdx = -999;
      for (var i = 1; i < bars.length; i++) {
        final s = hx.signals[i];
        if (s == 1) {
          expect(hx.greenLine[i], greaterThan(hx.redLine[i]));
          expect(s, isNot(equals(lastSignal)));
          expect(i - lastIdx, greaterThanOrEqualTo(10));
          lastSignal = s;
          lastIdx = i;
        } else if (s == -1) {
          expect(hx.greenLine[i], lessThan(hx.redLine[i]));
          expect(s, isNot(equals(lastSignal)));
          expect(i - lastIdx, greaterThanOrEqualTo(10));
          lastSignal = s;
          lastIdx = i;
        }
      }
    });

    test('ChartLayers keeps hx disabled by default and persists its switch', () {
      expect(ChartLayers().hx, isFalse);
      final layers = ChartLayers()..hx = true;
      expect(layers.copyWith().hx, isTrue);
      expect(layers.copyWith(hx: false).hx, isFalse);

      final restored = ChartLayers()..fromJson(layers.toJson());
      expect(restored.hx, isTrue);
      expect(layers.toJson().containsKey('hx'), isTrue);
    });
  });
}

List<Candle> _candles(Duration step, {int count = 200}) {
  final start = DateTime.utc(2026, 1, 1);
  var price = 100.0;
  return List<Candle>.generate(count, (i) {
    final target = 100.0 + 14.0 * math.sin(i / 14.0) + 0.04 * i;
    final open = price;
    final close = target;
    final high = math.max(open, close) + 0.9;
    final low = math.min(open, close) - 0.9;
    price = close;
    return Candle(
      start.add(step * i),
      open,
      high,
      low,
      close,
      1000.0 + (i % 5) * 120.0,
    );
  });
}
