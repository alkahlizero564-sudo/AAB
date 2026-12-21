import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/epro_indicator.dart';
import 'package:aab/analysis/fr_indicator.dart';
import 'package:aab/analysis/indicators.dart' show hhSeries;
import 'package:aab/analysis/wd_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  test('WD is the equal average of EPRO, FR and HH on closed candles', () {
    final candles = [
      for (var i = 0; i < 100; i++) _candle(100 + i * 0.2 + (i % 7) * 0.13),
    ];
    final wd = buildWd(candles).average;
    final epro = buildEpro(candles).average;
    final fr = buildFr(candles).average;
    final hh = hhSeries(candles.take(candles.length - 1).toList());

    expect(wd.length, candles.length);
    expect(wd.last.isNaN, isTrue);
    final index = 80;
    expect(wd[index], closeTo((epro[index] + fr[index] + hh[index]) / 3, 1e-10));
  });

  test('WD only emits a value when all three source lines are finite', () {
    final candles = [for (var i = 0; i < 45; i++) _candle(100 + i.toDouble())];
    final wd = buildWd(candles).average;
    expect(wd.take(29).every((v) => v.isNaN), isTrue);
    expect(wd.last.isNaN, isTrue);
  });

  test('an unconfirmed live candle does not alter the last published WD value', () {
    final candles = [for (var i = 0; i < 100; i++) _candle(100 + i * 0.2 + (i % 7) * 0.13)];
    final changedLive = [...candles]..[99] = _candle(99999);
    final first = buildWd(candles).average;
    final second = buildWd(changedLive).average;
    expect(first[98].isFinite, isTrue);
    expect(second[98], closeTo(first[98], 1e-12));
    expect(second[99].isNaN, isTrue);
  });

  test('WD can include the last candle when explicitly requested', () {
    final candles = [for (var i = 0; i < 100; i++) _candle(100 + i * 0.2 + (i % 7) * 0.13)];
    final wd = buildWd(candles, includeLastCandle: true).average;
    expect(wd.last.isFinite, isTrue);
  });

  test('WD layer is persisted and copied', () {
    final layers = ChartLayers()..wd = true;
    final restored = ChartLayers()..fromJson(layers.toJson());
    expect(restored.wd, isTrue);
    expect(layers.copyWith(wd: false).wd, isFalse);
  });
}

Candle _candle(double close) => Candle(
  DateTime.utc(2026, 1, 1), close - 0.1, close + 0.5, close - 0.5, close, 100,
);
