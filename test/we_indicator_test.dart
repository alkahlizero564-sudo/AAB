import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/we_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('WE — جودة اختراق الانضغاط', () {
    test('يدخل عند تحرير الانضغاط واختراق قمة 20 شمعة مع Q >= 0.60', () {
      final bars = _breakoutBars();
      final result = buildWe(bars);
      expect(result.signals[80], 1);
      expect(result.bullish[80], isTrue);
      expect(result.score[80], greaterThanOrEqualTo(20.0));
      expect(result.line[80].isFinite, isTrue);
      expect(result.line.length, bars.length);
      expect(result.trail.length, bars.length);
    });

    test('يخرج عند أول إغلاق تحت EMA20، والإشارات لا تتكرر داخل الصفقة', () {
      final result = buildWe(_breakoutBars(withExit: true));
      final entry = result.signals.indexOf(1);
      final exit = result.signals.indexOf(-1);
      expect(entry, 80);
      expect(exit, greaterThan(entry));
      expect(result.bullish[entry], isTrue);
      expect(result.bullish[exit], isFalse);
      expect(result.signals.where((signal) => signal == 1).length, 1);
      expect(result.signals.where((signal) => signal == -1).length, 1);
      for (var i = entry + 1; i < exit; i++) {
        expect(result.signals[i], 0);
        expect(result.bullish[i], isTrue);
      }
    });

    test('إشارات الدخول والخروج متناوبة ومتزامنة مع لون WE', () {
      final result = buildWe(_breakoutBars(withExit: true));
      var position = false;
      for (var i = 0; i < result.signals.length; i++) {
        final signal = result.signals[i];
        if (signal == 1) {
          expect(position, isFalse);
          position = true;
        } else if (signal == -1) {
          expect(position, isTrue);
          position = false;
        }
        expect(result.bullish[i], position);
      }
    });

    test('الحساب سببي: إضافة شموع مستقبلية لا تغير نتائج البادئة', () {
      final bars = _breakoutBars(withExit: true);
      final full = buildWe(bars);
      const prefixLength = 88;
      final prefix = buildWe(bars.sublist(0, prefixLength));
      for (var i = 0; i < prefixLength; i++) {
        expect(prefix.signals[i], full.signals[i]);
        expect(prefix.bullish[i], full.bullish[i]);
        if (prefix.score[i].isFinite) {
          expect(full.score[i], closeTo(prefix.score[i], 1e-10));
        } else {
          expect(full.score[i].isNaN, isTrue);
        }
        if (prefix.line[i].isFinite) {
          expect(full.line[i], closeTo(prefix.line[i], 1e-10));
        }
      }
    });

    test('ينتج EMA20 ودرجة محدودة ويحدّث آخر نقطة مع تغير الإغلاق الحي', () {
      final bars = _breakoutBars();
      final changed = [...bars];
      final last = changed.last;
      changed[changed.length - 1] = Candle(
        last.time,
        last.open,
        last.high + 0.03,
        last.low,
        last.close + 0.02,
        last.volume,
      );
      final before = buildWe(bars);
      final after = buildWe(changed);
      expect(before.line.last.isFinite, isTrue);
      expect(after.line.last.isFinite, isTrue);
      expect(after.line.last, isNot(closeTo(before.line.last, 1e-12)));
      for (final value in before.score.where((value) => value.isFinite)) {
        expect(value, inInclusiveRange(-100.0, 100.0));
      }
    });

    test('لا يسرّب NaN/Infinity من مدخل OHLCV تالف إلى كامل السلسلة', () {
      final bars = _breakoutBars(withExit: true);
      bars[55] = Candle(
        bars[55].time,
        double.nan,
        double.infinity,
        double.nan,
        double.nan,
        double.nan,
      );
      final result = buildWe(bars);
      for (var i = 20; i < bars.length; i++) {
        expect(result.line[i].isFinite, isTrue);
        expect(result.trail[i].isFinite, isTrue);
        expect(result.score[i].isFinite, isTrue);
      }
      expect(result.signals[80], 1);
    });

    test('يبقى WE قابلاً للتفعيل ويستعيد إعداد العرض', () {
      expect(ChartLayers().we, isFalse);
      final selected = ChartLayers()..we = true;
      final restored = ChartLayers()..fromJson(selected.toJson());
      final copied = selected.copyWith();
      expect(restored.we, isTrue);
      expect(copied.we, isTrue);
      expect(selected.copyWith(we: false).we, isFalse);
      expect(selected.toJson().containsKey('we'), isTrue);
    });

    test('يتعامل مع السلاسل القصيرة دون استثناء أو إشارة زائفة', () {
      final result = buildWe(_breakoutBars().take(12).toList());
      expect(result.signals.every((signal) => signal == 0), isTrue);
      expect(result.line.length, 12);
      expect(result.bullish.length, 12);
    });
  });
}

List<Candle> _breakoutBars({bool withExit = false}) {
  final start = DateTime.utc(2025, 1, 1);
  return [
    for (var i = 0; i < 110; i++)
      _bar(start.add(const Duration(hours: 4) * i), i, withExit),
  ];
}

Candle _bar(DateTime time, int i, bool withExit) {
  if (i < 80) {
    final close = 100.0 + (i.isEven ? 0.005 : -0.005);
    return Candle(time, close, close + 0.05, close - 0.05, close, 1000.0);
  }
  if (withExit && i >= 90) {
    const close = 99.0;
    return Candle(time, close + 0.02, close + 0.06, close - 0.06, close, 1000.0);
  }
  final close = i == 80 ? 100.80 : 100.80 + 0.01 * (i - 80);
  final open = i == 80 ? 100.0 : close - 0.005;
  final high = i == 80 ? 100.84 : close + 0.03;
  final low = i == 80 ? 100.45 : close - 0.03;
  return Candle(time, open, high, low, close, i == 80 ? 5000.0 : 1000.0);
}
