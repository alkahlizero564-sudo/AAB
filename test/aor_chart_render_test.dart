import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aab/models.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  testWidgets('AOR buy and sell signals paint on the native chart', (tester) async {
    await tester.pumpWidget(_chart(_bullishSetup()));
    await tester.pump();
    expect(find.byType(NativeChart), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_chart(_bearishSetup()));
    await tester.pump();
    expect(find.byType(NativeChart), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Widget _chart(List<Candle> candles) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 500,
          child: NativeChart(
            candles: candles,
            signal: null,
            sym: const MarketSymbol(
              'BTC/USD',
              'Bitcoin',
              'crypto',
              'BINANCE:BTCUSDT',
              2,
              false,
            ),
            tf: '15m',
            layers: ChartLayers()..aor = true,
          ),
        ),
      ),
    );

List<Candle> _bullishSetup() {
  final candles = <Candle>[];
  for (var i = 0; i < 22; i++) {
    candles.add(_candle(i, 100.2, 101, 99, 100.1));
  }
  candles.add(_candle(22, 100.8, 101, 99, 100.0));
  candles.add(_candle(23, 100.5, 104.5, 100.4, 104.0));
  candles.add(_candle(24, 104.0, 104.4, 103.9, 104.2));
  candles.add(_candle(25, 100.6, 102, 100.2, 101.5));
  candles.add(_candle(26, 101.5, 102, 101.0, 101.4));
  return candles;
}

List<Candle> _bearishSetup() {
  final candles = <Candle>[];
  for (var i = 0; i < 22; i++) {
    candles.add(_candle(i, 99.8, 101, 99, 99.9));
  }
  candles.add(_candle(22, 99.2, 101, 99, 100.0));
  candles.add(_candle(23, 99.5, 99.6, 95.5, 96.0));
  candles.add(_candle(24, 96.0, 96.1, 95.6, 95.8));
  candles.add(_candle(25, 99.4, 100, 98, 98.5));
  candles.add(_candle(26, 98.5, 99, 98.0, 98.4));
  return candles;
}

Candle _candle(int index, double open, double high, double low, double close) =>
    Candle(
      DateTime.utc(2026, 1, 1).add(Duration(minutes: index)),
      open,
      high,
      low,
      close,
      100,
    );
