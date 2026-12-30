import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/is_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('IS dual-line indicator (HH + FR + EPRO)', () {
    test('returns NaN/zero outputs when fewer than 50 closed candles exist', () {
      final shortBars = _candles(const Duration(hours: 4), count: 50);
      final res = buildIs(shortBars); // excludes live tail -> 49 closed bars

      expect(res.green.length, equals(50));
      expect(res.red.length, equals(50));
      expect(res.state.length, equals(50));
      expect(res.signal.length, equals(50));
      expect(res.green.every((v) => v.isNaN), isTrue);
      expect(res.red.every((v) => v.isNaN), isTrue);
      expect(res.state.every((v) => v == 0), isTrue);
      expect(res.signal.every((v) => v == 0), isTrue);
    });

    test('computes causally across timeframes and excludes live tail by default', () {
      final minuteBars = _candles(const Duration(minutes: 5));
      final dailyBars = _candles(const Duration(days: 1));
      final intraday = buildIs(minuteBars);
      final daily = buildIs(dailyBars);
      final prefix = buildIs(minuteBars.sublist(0, 120));

      expect(intraday.green.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.red.where((v) => v.isFinite), isNotEmpty);
      expect(intraday.green.last.isNaN, isTrue);
      expect(intraday.red.last.isNaN, isTrue);

      for (var i = 0; i < minuteBars.length; i++) {
        if (intraday.green[i].isFinite) {
          expect(daily.green[i], closeTo(intraday.green[i], 1e-10));
          expect(daily.red[i], closeTo(intraday.red[i], 1e-10));
          expect(daily.state[i], equals(intraday.state[i]));
          expect(daily.signal[i], equals(intraday.signal[i]));
        } else {
          expect(daily.green[i].isNaN, isTrue);
          expect(daily.red[i].isNaN, isTrue);
        }
        if (i < 119) {
          if (prefix.green[i].isFinite) {
            expect(prefix.green[i], closeTo(intraday.green[i], 1e-10));
            expect(prefix.red[i], closeTo(intraday.red[i], 1e-10));
            expect(prefix.state[i], equals(intraday.state[i]));
            expect(prefix.signal[i], equals(intraday.signal[i]));
          } else {
            expect(prefix.green[i].isNaN, isTrue);
            expect(prefix.red[i].isNaN, isTrue);
          }
        }
      }
    });

    test('does not let an unconfirmed final candle alter published lines', () {
      final original = _candles(const Duration(hours: 4), count: 140);
      final modified = [...original]
        ..[139] = _candle(original[139].time, 99999.0);
      final a = buildIs(original);
      final b = buildIs(modified);

      expect(a.green[139].isNaN, isTrue);
      expect(b.green[139].isNaN, isTrue);
      expect(a.green[138], closeTo(b.green[138], 1e-12));
      expect(a.red[138], closeTo(b.red[138], 1e-12));
      expect(a.state[138], equals(b.state[138]));
    });

    test('keeps IS disabled by default and persists its switch', () {
      expect(ChartLayers().isLine, isFalse);
      final selected = ChartLayers()..isLine = true;
      final restored = ChartLayers()..fromJson(selected.toJson());
      final copied = selected.copyWith();

      expect(restored.isLine, isTrue);
      expect(copied.isLine, isTrue);
      expect(selected.copyWith(isLine: false).isLine, isFalse);
      expect(selected.toJson().containsKey('is'), isTrue);
    });
  });
}

List<Candle> _candles(Duration step, {int count = 180}) {
  final start = DateTime.utc(2025, 1, 1);
  return [
    for (var i = 0; i < count; i++)
      _candle(
        start.add(step * i),
        100.0 + i * 0.15 + math.sin(i * 0.22) * 3.5 + math.cos(i * 0.07) * 2.0,
      ),
  ];
}

Candle _candle(DateTime time, double close) => Candle(
      time,
      close - 0.3,
      close + 1.1,
      close - 1.1,
      close,
      100,
    );
