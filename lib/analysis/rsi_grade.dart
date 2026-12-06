import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';

/// Cutler RSI: متوسط بسيط لمكاسب وخسائر آخر [period] تغيّرات،
/// فيستجيب أسرع من تنعيم Wilder التقليدي عند استخدام فترة قصيرة.
List<double> cutlerRsi(List<double> prices, [int period = 7]) {
  final out = List<double>.filled(prices.length, double.nan);
  if (period < 1 || prices.length <= period) return out;
  for (var i = period; i < prices.length; i++) {
    var gains = 0.0;
    var losses = 0.0;
    for (var j = i - period + 1; j <= i; j++) {
      final change = prices[j] - prices[j - 1];
      if (change > 0) {
        gains += change;
      } else if (change < 0) {
        losses -= change;
      }
    }
    if (losses == 0) {
      out[i] = gains == 0 ? 50 : 100;
    } else {
      final rs = gains / losses;
      out[i] = 100 - 100 / (1 + rs);
    }
  }
  return out;
}

List<double> rsiValues(List<Candle> candles,
    {required int period, required bool cutler}) {
  final closes = candles.map((c) => c.close).toList(growable: false);
  return cutler ? cutlerRsi(closes, period) : rsi(closes, period);
}

/// إشارة لا تظهر إلا بعد انعطاف محلي وتأكيد صعود/هبوط RSI في شمعتين مغلقتين.
/// الدرجة تقيس عمق التشبع السابق فقط، ولا تمثل احتمال نجاح الصفقة.
ChartMark? rsiGradeAt(
  List<Candle> candles,
  List<double> values,
  int i, {
  required String prefix,
}) {
  if (i < 3 || i >= candles.length || values.length != candles.length) return null;
  for (var j = i - 3; j <= i; j++) {
    if (!values[j].isFinite) return null;
  }

  final buyTurn = values[i] > values[i - 1] &&
      values[i - 1] > values[i - 2] &&
      values[i - 2] <= values[i - 3];
  final sellTurn = values[i] < values[i - 1] &&
      values[i - 1] < values[i - 2] &&
      values[i - 2] >= values[i - 3];
  if (buyTurn == sellTurn) return null;

  final from = math.max(0, i - 5).toInt();
  var extreme = buyTurn ? double.infinity : -double.infinity;
  for (var j = from; j <= i - 2; j++) {
    if (!values[j].isFinite) continue;
    extreme = buyTurn
        ? math.min(extreme, values[j]).toDouble()
        : math.max(extreme, values[j]).toDouble();
  }

  final grade = buyTurn ? _buyGrade(extreme) : _sellGrade(extreme);
  if (grade == null) return null;
  return ChartMark(candles[i].ts, buyTurn ? 1 : -1, '$prefix$grade');
}

String? _buyGrade(double low) {
  if (low <= 15) return 'A';
  if (low <= 20) return 'B';
  if (low <= 25) return 'C';
  if (low <= 30) return 'D';
  if (low <= 40) return 'E';
  return null;
}

String? _sellGrade(double high) {
  if (high >= 85) return 'A';
  if (high >= 80) return 'B';
  if (high >= 75) return 'C';
  if (high >= 70) return 'D';
  if (high >= 60) return 'E';
  return null;
}

List<ChartMark> rsiGradeMarks(
  List<Candle> candles, {
  required int period,
  required bool cutler,
  required String prefix,
  int scanBars = 240,
}) {
  if (candles.length < period + 6) return const [];
  final lastClosed = candles.length - 2;
  if (lastClosed < period + 3) return const [];
  final values = rsiValues(candles, period: period, cutler: cutler);
  final first = math.max(period + 3, lastClosed - scanBars + 1).toInt();
  final marks = <ChartMark>[];
  var lastSignal = -100000;
  for (var i = first; i <= lastClosed; i++) {
    final mark = rsiGradeAt(candles, values, i, prefix: prefix);
    if (mark == null || i - lastSignal < 4) continue;
    marks.add(mark);
    lastSignal = i;
  }
  return marks;
}

String rsiGradeStatus(
  List<Candle> candles, {
  required int period,
  required bool cutler,
}) {
  if (candles.length < period + 6) return 'بيانات RSI غير كافية';
  final lastClosed = candles.length - 2;
  final values = rsiValues(candles, period: period, cutler: cutler);
  final mark = rsiGradeAt(candles, values, lastClosed, prefix: '');
  if (mark == null) return 'لا توجد إشارة مصادق عليها عند آخر إغلاق';
  return '${mark.bias > 0 ? 'شراء' : 'بيع'} درجة ${mark.text}';
}
