import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/et_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('ET single overlay line', () {
    test('keeps the live candle out of the published line and signals', () {
      final candles = [for (var i = 0; i < 80; i++) _candle(100 + i * 0.4)];
      final result = buildEt(candles);

      expect(result.line.last.isNaN, isTrue);
      expect(result.field.last.isNaN, isTrue);
      expect(result.signals.every((signal) => signal.i < candles.length - 1),
          isTrue);
    });

    test('changing the unconfirmed tail does not change earlier values', () {
      final original = [for (var i = 0; i < 80; i++) _candle(100 + i * 0.4)];
      final changed = [...original]..[79] = _candle(99999);
      final first = buildEt(original);
      final second = buildEt(changed);

      for (var i = 0; i < original.length - 1; i++) {
        if (first.line[i].isFinite) {
          expect(second.line[i], closeTo(first.line[i], 1e-12));
        } else {
          expect(second.line[i].isNaN, isTrue);
        }
        if (first.field[i].isFinite) {
          expect(second.field[i], closeTo(first.field[i], 1e-12));
        } else {
          expect(second.field[i].isNaN, isTrue);
        }
      }
    });

    test('uses warm-up periods and returns bounded trend values', () {
      final candles = [for (var i = 0; i < 90; i++) _candle(100 + i * 0.2)];
      final result = buildEt(candles);

      expect(result.line.take(20).any((value) => value.isFinite), isFalse);
      expect(result.line.any((value) => value.isFinite), isTrue);
      expect(result.trend.where((value) => value.isFinite).every(
          (value) => value >= -1 && value <= 1), isTrue);
    });

    test('persists ET independently in ChartLayers', () {
      final layers = ChartLayers()..et = true;
      final restored = ChartLayers()..fromJson(layers.toJson());
      final copied = layers.copyWith();

      expect(restored.et, isTrue);
      expect(copied.et, isTrue);
      expect(layers.copyWith(et: false).et, isFalse);
    });
  });
}

Candle _candle(double close) => Candle(
      DateTime.utc(2026, 1, 1),
      close - 0.1,
      close + 0.5,
      close - 0.5,
      close,
      100,
    );
