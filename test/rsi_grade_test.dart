import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/rsi_grade.dart';
import 'package:aab/models.dart';

void main() {
  group('Cutler RSI fast signals', () {
    test('returns neutral 50 when all recent price changes are zero', () {
      final values = cutlerRsi(List<double>.filled(20, 42), 7);

      expect(values[7], 50);
      expect(values.last, 50);
    });

    test('requires two rising confirmations and grades the earlier oversold extreme', () {
      final candles = _candles(12);
      final values = List<double>.filled(12, double.nan)
        ..[7] = 22
        ..[8] = 15
        ..[9] = 20
        ..[10] = 30
        ..[11] = -999;

      final mark = rsiGradeAt(candles, values, 10, prefix: '');
      final laterChanged = List<double>.of(values)..[11] = 999;
      final sameMark = rsiGradeAt(candles, laterChanged, 10, prefix: '');

      expect(mark, isNotNull);
      expect(mark!.bias, 1);
      expect(mark.text, 'A');
      expect(sameMark!.bias, mark.bias);
      expect(sameMark.text, mark.text);
      expect(sameMark.ts, mark.ts);

      values[10] = 18; // لا توجد الزيادة الثانية المطلوبة.
      expect(rsiGradeAt(candles, values, 10, prefix: ''), isNull);
    });

    test('does not publish a signal on the final, potentially live candle', () {
      const closes = [
        100.0,
        102,
        99,
        100,
        101,
        103,
        100,
        98,
        99,
        100,
        99,
        102,
        100,
        97,
        99,
        100,
        99,
        96,
        94,
        97,
        96,
      ];
      final candles = [
        for (var i = 0; i < closes.length; i++) _candle(i, closes[i].toDouble()),
      ];
      final values = rsiValues(candles, period: 7);
      expect(
        rsiGradeAt(candles, values, candles.length - 1, prefix: ''),
        isNotNull,
      );

      final published = rsiGradeMarks(candles, prefix: 'S');
      expect(published.any((mark) => mark.ts == candles.last.ts), isFalse);
    });
  });
}

List<Candle> _candles(int count) => [
  for (var i = 0; i < count; i++) _candle(i, 100),
];

Candle _candle(int index, double close) => Candle(
  DateTime.utc(2026, 1, 1).add(Duration(minutes: index)),
  close,
  close,
  close,
  close,
);
