import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/poc_indicator.dart';
import 'package:aab/models.dart';

Candle _bar(
  int index, {
  required double low,
  required double high,
  required double close,
  double volume = 1,
}) {
  final time = DateTime.utc(2024).add(Duration(minutes: index));
  return Candle(time, close, high, low, close, volume);
}

void main() {
  group('moving POC', () {
    test('price-side state is green above, red below, and neutral at POC', () {
      expect(movingPocPriceSide(10.1, 10.0), 1);
      expect(movingPocPriceSide(9.9, 10.0), -1);
      expect(movingPocPriceSide(10.0, 10.0), 0);
      expect(movingPocPriceSide(double.nan, 10.0), 0);
      expect(movingPocPriceSide(10.0, double.nan), 0);
    });

    test('3/3 signal requires alignment and emits once on closed-bar changes', () {
      final poc = List<double>.filled(6, 10.0);
      final epro = [11.0, 11.0, 9.0, 11.0, 9.0, 11.0];
      final hh = [12.0, 12.0, 9.0, 9.0, 9.0, 11.0];
      final fr = [13.0, 12.0, 8.0, 9.0, 8.0, 11.0];

      final confirmed = buildPocConfluenceSignals(poc, epro, hh, fr);
      expect(confirmed.map((signal) => signal.index), [0, 2, 4]);
      expect(confirmed.map((signal) => signal.direction), [1, -1, -1]);

      final includingLive = buildPocConfluenceSignals(
        poc,
        epro,
        hh,
        fr,
        includeLastSignal: true,
      );
      expect(includingLive.map((signal) => signal.index), [0, 2, 4, 5]);
      expect(includingLive.last.isBuy, isTrue);
    });

    test('allocates candle volume across the bins touched by its range', () {
      final result = buildMovingPoc(
        [
          _bar(0, low: 0.1, high: 0.9, close: 0.5, volume: 100),
          _bar(1, low: 1.1, high: 1.9, close: 1.5, volume: 10),
        ],
        lookback: 2,
        bins: 2,
        atrPeriod: 1,
        slopeBars: 1,
      );

      expect(result.poc[0].isNaN, isTrue);
      expect(result.poc[1], closeTo(0.55, 1e-9));
      expect(result.signals, isEmpty);
    });

    test('leaves POC undefined when the window has no usable volume', () {
      final result = buildMovingPoc(
        [
          _bar(0, low: 0, high: 1, close: 0.5, volume: 0),
          _bar(1, low: 0.2, high: 1.2, close: 0.8, volume: 0),
        ],
        lookback: 2,
        bins: 3,
        atrPeriod: 1,
        slopeBars: 1,
      );

      expect(result.poc.every((value) => value.isNaN), isTrue);
    });

    test('skips zero-volume bars when filling the profile window', () {
      final result = buildMovingPoc(
        [
          _bar(0, low: 0.1, high: 0.9, close: 0.5, volume: 100),
          _bar(1, low: -100, high: 100, close: 0, volume: 0),
          _bar(2, low: 1.1, high: 1.9, close: 1.5, volume: 10),
          _bar(3, low: -200, high: 200, close: 0, volume: 0),
        ],
        lookback: 2,
        bins: 2,
        atrPeriod: 1,
        slopeBars: 1,
      );

      expect(result.poc[1].isNaN, isTrue);
      expect(result.poc[2], closeTo(0.55, 1e-9));
      expect(result.poc[3], closeTo(0.55, 1e-9));
    });

    test('buy signal requires rising POC, retest, and confirmation close', () {
      final candles = [
        _bar(0, low: 9.8, high: 10.4, close: 10.1),
        _bar(1, low: 9.8, high: 10.3, close: 10.1),
        _bar(2, low: 10.0, high: 10.7, close: 10.4),
        _bar(3, low: 10.2, high: 10.8, close: 10.6),
        _bar(4, low: 10.8, high: 11.2, close: 11.0),
        _bar(5, low: 10.5, high: 11.0, close: 10.9),
        _bar(6, low: 10.9, high: 11.4, close: 11.2),
      ];
      final poc = [10.0, 10.0, 10.5, 10.6, 10.7, 10.8, 11.0];
      final atr = List<double>.filled(candles.length, 1.0);

      expect(movingPocSignalDirection(candles, poc, atr, 6, slopeBars: 5), 1);
    });

    test(
      'sell signal requires falling POC, retest, and confirmation close',
      () {
        final candles = [
          _bar(0, low: 10.6, high: 11.3, close: 11.0),
          _bar(1, low: 10.7, high: 11.3, close: 11.0),
          _bar(2, low: 10.4, high: 11.0, close: 10.7),
          _bar(3, low: 10.2, high: 10.9, close: 10.6),
          _bar(4, low: 9.8, high: 10.2, close: 9.9),
          _bar(5, low: 10.0, high: 10.4, close: 10.1),
          _bar(6, low: 9.5, high: 10.0, close: 9.8),
        ];
        final poc = [11.0, 11.0, 10.8, 10.7, 10.5, 10.2, 10.0];
        final atr = List<double>.filled(candles.length, 1.0);

        expect(
          movingPocSignalDirection(candles, poc, atr, 6, slopeBars: 5),
          -1,
        );
      },
    );

    test('does not emit a signal on the potentially live final candle', () {
      final candles = [
        _bar(0, low: 0, high: 1.1, close: 1.0),
        _bar(1, low: 1.0, high: 1.4, close: 1.3),
        _bar(2, low: 1.1, high: 1.5, close: 1.3),
        _bar(3, low: 1.6, high: 1.8, close: 1.7),
      ];
      final result = buildMovingPoc(
        candles,
        lookback: 2,
        bins: 1,
        atrPeriod: 1,
        slopeBars: 1,
      );
      final withLiveSignal = buildMovingPoc(
        candles,
        lookback: 2,
        bins: 1,
        atrPeriod: 1,
        slopeBars: 1,
        includeLastSignal: true,
      );

      expect(result.poc, hasLength(candles.length));
      expect(withLiveSignal.signals.map((signal) => signal.index), contains(3));
      expect(
        result.signals.every((signal) => signal.index < candles.length - 1),
        isTrue,
      );
      expect(result.signals.map((signal) => signal.index), isNot(contains(3)));
    });
  });
}
