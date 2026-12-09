import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/epro_indicator.dart';
import 'package:aab/analysis/fr_indicator.dart';
import 'package:aab/analysis/gf_indicator.dart';
import 'package:aab/analysis/indicators.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('GF EPRO + HH + FR composite', () {
    test('uses the exact three lines implemented by the application', () {
      final candles = _trendAndBreakout();
      final result = buildGf(candles);
      final epro = buildEpro(candles).average;
      final fr = buildFr(candles).average;
      final hh = hhSeries(candles);

      for (var i = 0; i < candles.length; i++) {
        _expectSame(result.epro[i], epro[i]);
        _expectSame(result.fr[i], fr[i]);
        _expectSame(result.hh[i], hh[i]);
      }
    });

    test('confirms signals only after a closed break and enters next open', () {
      final candles = _trendAndBreakout();
      // The synthetic fixture has a deliberately distant historical swing low;
      // relax only the risk cap here to exercise signal timing and level math.
      final result = buildGf(
        candles,
        config: const GfConfig(maxRiskAtr: 4),
      );

      expect(result.signals, isNotEmpty);
      for (final signal in result.signals) {
        expect(signal.score, 3);
        expect(signal.entryIndex, signal.i + 1);
        expect(signal.entry, candles[signal.entryIndex].open);
        expect(signal.i, lessThan(candles.length - 1));
        if (signal.dir > 0) {
          expect(signal.stop, lessThan(signal.entry));
          expect(signal.target1, greaterThan(signal.entry));
          expect(signal.target2, greaterThan(signal.target1));
          expect(signal.target3, greaterThan(signal.target2));
        } else {
          expect(signal.stop, greaterThan(signal.entry));
          expect(signal.target1, lessThan(signal.entry));
          expect(signal.target2, lessThan(signal.target1));
          expect(signal.target3, lessThan(signal.target2));
        }
      }
    });

    test(
      'changing the live tail cannot alter prior indicator values or decisions',
      () {
        final candles = _trendAndBreakout();
        final changed = [...candles];
        final last = candles.length - 1;
        changed[last] = Candle(
          candles[last].time,
          candles[last].open + 2,
          candles[last].high + 20,
          candles[last].low - 20,
          candles[last].close + 10,
          candles[last].volume * 3,
        );

        final a = buildGf(candles);
        final b = buildGf(changed);
        for (var i = 0; i < last; i++) {
          _expectSame(a.epro[i], b.epro[i]);
          _expectSame(a.fr[i], b.fr[i]);
          _expectSame(a.hh[i], b.hh[i]);
          expect(a.eproTrend[i], b.eproTrend[i]);
          expect(a.hhTrend[i], b.hhTrend[i]);
          expect(a.frTrend[i], b.frTrend[i]);
          _expectSame(a.lastSwingHigh[i], b.lastSwingHigh[i]);
          _expectSame(a.lastSwingLow[i], b.lastSwingLow[i]);
        }
        final cutoff = last - 1;
        final earlierA = a.signals.where((s) => s.i < cutoff).toList();
        final earlierB = b.signals.where((s) => s.i < cutoff).toList();
        expect(earlierB.length, earlierA.length);
        for (var i = 0; i < earlierA.length; i++) {
          expect(earlierB[i].i, earlierA[i].i);
          expect(earlierB[i].dir, earlierA[i].dir);
          _expectSame(earlierB[i].entry, earlierA[i].entry);
        }
      },
    );

    test('empty or flat inputs return no false signals', () {
      expect(buildGf(const []).signals, isEmpty);
      final flat = [for (var i = 0; i < 100; i++) _candle(i, 100)];
      expect(buildGf(flat).signals, isEmpty);
    });

    test(
      'persists the GF chart layer independently of LO and legacy settings',
      () {
        final layers = ChartLayers()..gf = true;
        final restored = ChartLayers()..fromJson(layers.toJson());
        final copied = layers.copyWith();
        final old = ChartLayers()..fromJson({'lo': true});

        expect(restored.gf, isTrue);
        expect(copied.gf, isTrue);
        expect((layers.copyWith(gf: false)).gf, isFalse);
        expect(old.gf, isFalse);
        expect(old.lo, isTrue);
      },
    );
  });
}

List<Candle> _trendAndBreakout() {
  final out = <Candle>[];
  var close = 100.0;
  for (var i = 0; i < 260; i++) {
    double next;
    if (i < 170) {
      next = 100 + i * 0.025 + 0.4 * math.sin(i * 0.42);
    } else if (i < 195) {
      next = 104.25 + 0.1 * math.sin(i * 0.65);
    } else {
      next = 104.25 + (i - 195) * 0.18 + 0.6;
    }
    final open = close;
    close = next;
    final rising = close >= open;
    out.add(
      Candle(
        DateTime.utc(2026, 1, 1).add(Duration(minutes: i * 15)),
        open,
        math.max(open, close) + (rising ? 0.22 : 0.01),
        math.min(open, close) - (rising ? 0.01 : 0.22),
        close,
        i == 196 ? 300 : 100,
      ),
    );
  }
  return out;
}

Candle _candle(int index, double close) => Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: index * 15)),
      close,
      close + 0.5,
      close - 0.5,
      close,
      100,
    );

void _expectSame(double a, double b) {
  if (a.isNaN || b.isNaN) {
    expect(a.isNaN, b.isNaN);
  } else {
    expect(a, closeTo(b, 1e-12));
  }
}
