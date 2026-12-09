import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/ss_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('SS breakout and structure', () {
    test(
        'extends rising support to equal highs before an upward breakout signal',
        () {
      final candles = _equalHighsBreakout();
      final result = buildSs(candles, atrPeriod: 3);

      final line = result.lines.firstWhere(
        (line) => line.type == SsLineType.equalHighs,
      );
      expect(line.firstIndex, 5);
      expect(line.secondIndex, 10);
      final support = result.lines.firstWhere(
        (line) => line.type == SsLineType.risingLows,
      );
      expect(support.intersectionIndex, closeTo(32.5, 1e-9));
      expect(support.priceAt(support.intersectionIndex!), closeTo(105, 1e-9));
      expect(line.endIndex, greaterThanOrEqualTo(34));
      expect(result.signals, hasLength(1));
      expect(result.signals.single.index, 34);
      expect(result.signals.single.direction, 1);
      expect(result.signals.single.brokenLine, SsLineType.equalHighs);
    });

    test(
        'extends falling resistance to equal lows before a downward breakout signal',
        () {
      final candles = _equalLowsBreakout();
      final result = buildSs(candles, atrPeriod: 3);

      final line = result.lines.firstWhere(
        (line) => line.type == SsLineType.equalLows,
      );
      expect(line.firstIndex, 5);
      expect(line.secondIndex, 10);
      final resistance = result.lines.firstWhere(
        (line) => line.type == SsLineType.fallingHighs,
      );
      expect(resistance.intersectionIndex, closeTo(32.5, 1e-9));
      expect(
          resistance.priceAt(resistance.intersectionIndex!), closeTo(95, 1e-9));
      expect(result.signals, hasLength(1));
      expect(result.signals.single.index, 34);
      expect(result.signals.single.direction, -1);
      expect(result.signals.single.brokenLine, SsLineType.equalLows);
    });

    test('builds descending-resistance and ascending-support trendlines', () {
      final candles = _trendlines();
      final result = buildSs(candles, atrPeriod: 3);
      final resistance = result.lines.firstWhere(
        (line) => line.type == SsLineType.fallingHighs,
      );
      final support = result.lines.firstWhere(
        (line) => line.type == SsLineType.risingLows,
      );

      expect(resistance.secondPrice, lessThan(resistance.firstPrice));
      expect(support.secondPrice, greaterThan(support.firstPrice));
      expect(resistance.priceAt(15), lessThan(resistance.priceAt(10)));
      expect(support.priceAt(15), greaterThan(support.priceAt(10)));
    });

    test('empty and flat inputs do not create levels or signals', () {
      final empty = buildSs(const []);
      expect(empty.lines, isEmpty);
      expect(empty.signals, isEmpty);
      expect(empty.atrValues, isEmpty);

      final flat = [for (var i = 0; i < 80; i++) _bar(i)];
      final result = buildSs(flat, atrPeriod: 3);
      expect(result.lines, isEmpty);
      expect(result.signals, isEmpty);
    });

    test('changing the unfinished tail cannot change prior SS signals', () {
      final candles = _equalHighsBreakout();
      final changed = [...candles];
      final last = changed.length - 1;
      changed[last] = _bar(last, open: 80, close: 125, high: 130, low: 75);
      final before = buildSs(candles, atrPeriod: 3);
      final after = buildSs(changed, atrPeriod: 3);

      final cutoff = last - 1;
      final oldSignals = before.signals.where((s) => s.index < cutoff).toList();
      final newSignals = after.signals.where((s) => s.index < cutoff).toList();
      expect(newSignals.map((s) => (s.index, s.direction, s.brokenLine)),
          oldSignals.map((s) => (s.index, s.direction, s.brokenLine)));
    });

    test('SS chart layer is persisted and copied independently', () {
      final layers = ChartLayers()..ss = true;
      final restored = ChartLayers()..fromJson(layers.toJson());
      final copied = layers.copyWith();
      final legacy = ChartLayers()..fromJson({'gf': true, 'lo': true});

      expect(restored.ss, isTrue);
      expect(copied.ss, isTrue);
      expect(layers.copyWith(ss: false).ss, isFalse);
      expect(legacy.ss, isFalse);
      expect(legacy.gf, isTrue);
      expect(legacy.lo, isTrue);
    });
  });
}

List<Candle> _equalHighsBreakout() => [
      for (var i = 0; i < 44; i++)
        _bar(
          i,
          high: i == 5 || i == 10
              ? 105
              : i == 34
                  ? 106
                  : 101,
          low: i == 5
              ? 94
              : i == 10
                  ? 96
                  : 99,
          open: 100,
          close: i == 34 ? 106 : 100,
        ),
    ];

List<Candle> _equalLowsBreakout() => [
      for (var i = 0; i < 44; i++)
        _bar(
          i,
          high: i == 5
              ? 106
              : i == 10
                  ? 104
                  : 101,
          low: i == 5 || i == 10
              ? 95
              : i == 34
                  ? 94
                  : 99,
          open: 100,
          close: i == 34 ? 94 : 100,
        ),
    ];

List<Candle> _trendlines() => [
      for (var i = 0; i < 24; i++)
        _bar(
          i,
          high: i == 5
              ? 106
              : i == 10
                  ? 104
                  : 101,
          low: i == 6
              ? 94
              : i == 11
                  ? 96
                  : 99,
        ),
    ];

Candle _bar(
  int index, {
  double open = 100,
  double close = 100,
  double high = 101,
  double low = 99,
}) =>
    Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: index * 5)),
      open,
      high,
      low,
      close,
      100,
    );
