import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/epro_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('EPRO adaptive close average', () {
    test('initializes from the first 30 closes and excludes the live tail', () {
      final candles = [for (var i = 1; i <= 31; i++) _candle(i, i.toDouble())];
      final result = buildEpro(candles);

      expect(result.average.take(29).every((value) => value.isNaN), isTrue);
      expect(result.average[29], closeTo(15.5, 1e-12));
      expect(result.average[30].isNaN, isTrue);
      expect(result.signals, isEmpty);

      final includingLast = buildEpro(candles, includeLastCandle: true);
      expect(includingLast.average[30].isFinite, isTrue);
    });

    test('uses ER, median absolute close change, and the specified recurrence', () {
      final closes = _risingSeed()..add(110);
      final candles = [
        for (var i = 0; i < closes.length; i++)
          // Vary OHLCV independently: EPRO must depend only on close.
          _candle(i, closes[i], open: 900 + i, high: 1200 + i, low: 1, volume: i.toDouble()),
      ];
      final result = buildEpro(candles, includeLastCandle: true);
      final tanhPointFour = (math.exp(0.8) - 1) / (math.exp(0.8) + 1);
      final expected = 109 + 1.25 * tanhPointFour;

      expect(result.average[29], closeTo(109, 1e-12));
      expect(result.efficiencyRatio[30], closeTo(1, 1e-12));
      expect(result.medianAbsChange[30], closeTo(1, 1e-12));
      expect(result.average[30], closeTo(expected, 1e-10));
    });

    test('confirms upward and downward threshold crossings with a three-bar slope', () {
      final buy = buildEpro(_buySetup());
      final sell = buildEpro(_sellSetup());

      expect(buy.signals, hasLength(1));
      expect(buy.signals.single.index, 33);
      expect(buy.signals.single.isBuy, isTrue);
      expect(buy.average[33], greaterThan(buy.average[30]));

      expect(sell.signals, hasLength(1));
      expect(sell.signals.single.index, 33);
      expect(sell.signals.single.isBuy, isFalse);
      expect(sell.average[33], lessThan(sell.average[30]));
    });

    test('rejects an otherwise crossing move when ER is below 0.25', () {
      final closes = <double>[];
      for (var i = 0; i < 20; i++) {
        closes.add(100.3);
      }
      for (var i = 20; i < 30; i++) {
        closes.add(i.isEven ? 99.8 : 100.2);
      }
      closes.addAll([100.2, 100.2, 100.2, 100.7, 101.0]);
      final result = buildEpro(_candles(closes));

      expect(result.efficiencyRatio[33], lessThan(eproMinEfficiency));
      expect(result.medianAbsChange[33], greaterThan(0));
      expect(result.average[33], greaterThan(result.average[30]));
      expect(result.signals, isEmpty);
    });

    test('does not let a changed, unconfirmed last candle affect published output', () {
      final original = _buySetup();
      final changedTail = [...original];
      changedTail[34] = _candle(34, 99999);

      final first = buildEpro(original);
      final second = buildEpro(changedTail);

      expect(first.average[34].isNaN, isTrue);
      expect(second.average[34].isNaN, isTrue);
      expect(first.average[33], closeTo(second.average[33], 1e-12));
      expect(first.signals.map((s) => (s.index, s.direction)),
          second.signals.map((s) => (s.index, s.direction)));
    });

    test('persists the EPRO toggle and remains backward compatible with old settings', () {
      final layers = ChartLayers()..epro = true;
      final restored = ChartLayers()..fromJson(layers.toJson());
      final copied = layers.copyWith();
      final oldSettings = ChartLayers()..fromJson({'d': true});

      expect(restored.epro, isTrue);
      expect(copied.epro, isTrue);
      expect(oldSettings.epro, isFalse);
      expect(oldSettings.d, isTrue);
    });
  });
}

List<double> _risingSeed() {
  final closes = [for (var i = 0; i < 20; i++) 111.25];
  closes.addAll([for (var i = 0; i < 10; i++) 100.0 + i]);
  return closes;
}

List<Candle> _buySetup() => _candles([
      ..._risingSeed(),
      109,
      109,
      109,
      110,
      111, // unconfirmed live tail
    ]);

List<Candle> _sellSetup() {
  final closes = [for (var i = 0; i < 20; i++) 88.75];
  closes.addAll([for (var i = 0; i < 10; i++) 100.0 - i]);
  closes.addAll([91, 91, 91, 90, 89]); // final element is the live tail
  return _candles(closes);
}

List<Candle> _candles(List<double> closes) => [
      for (var i = 0; i < closes.length; i++) _candle(i, closes[i]),
    ];

Candle _candle(
  int index,
  double close, {
  double? open,
  double? high,
  double? low,
  double volume = 100,
}) =>
    Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: index)),
      open ?? close - 0.1,
      high ?? close + 0.5,
      low ?? close - 0.5,
      close,
      volume,
    );
