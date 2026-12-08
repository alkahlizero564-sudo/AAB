import 'package:flutter_test/flutter_test.dart';
import 'package:aab/analysis/an0_indicator.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  group('AN0 research indicator', () {
    test('detects a confirmed FR-over-EPRO buy setup and builds 1R levels', () {
      final candles = _reversalCandles();
      final result = buildAn0(candles);

      final trade = result.trades.firstWhere((item) => item.signalIndex == 59);
      expect(trade.entryIndex, 60);
      expect(trade.entry, greaterThan(trade.stop));
      expect(trade.target - trade.entry, closeTo(trade.risk, 1e-10));
      expect(trade.exitReason, isNotEmpty);
    });

    test('excludes the live final candle from lines and signal decisions', () {
      final candles = _reversalCandles();
      final changedLiveTail = [...candles];
      final live = changedLiveTail.last;
      changedLiveTail[changedLiveTail.length - 1] = Candle(
        live.time,
        live.open,
        live.open + 500,
        live.open - 500,
        live.open + 300,
        live.volume,
      );

      final original = buildAn0(candles);
      final changed = buildAn0(changedLiveTail);
      expect(original.eproAverage.last.isNaN, isTrue);
      expect(original.frAverage.last.isNaN, isTrue);
      expect(
        original.trades.map((trade) => trade.signalIndex).toList(),
        changed.trades.map((trade) => trade.signalIndex).toList(),
      );
      expect(original.trades.first.entry, changed.trades.first.entry);
    });

    test('persists AN0 disabled by default and restores/copies its toggle', () {
      final defaults = ChartLayers();
      expect(defaults.an0, isFalse);

      final layers = ChartLayers()..an0 = true;
      final restored = ChartLayers()..fromJson(layers.toJson());
      expect(restored.an0, isTrue);
      expect(layers.copyWith().an0, isTrue);
      expect(layers.copyWith(an0: false).an0, isFalse);
      expect(layers.toJson()['an0'], isTrue);
    });
  });
}

List<Candle> _reversalCandles() {
  final closes = <double>[
    for (var i = 0; i < 35; i++) 200 - 0.3 * i,
    for (var i = 1; i <= 49; i++) 200 - 0.3 * 34 + 0.05 * i,
  ];
  return [
    for (var i = 0; i < closes.length; i++)
      Candle(
        DateTime.utc(2026, 1, 1).add(Duration(minutes: i * 30)),
        closes[i] - 0.5,
        closes[i] + 0.5,
        closes[i] - 0.8,
        closes[i],
        100,
      ),
  ];
}
