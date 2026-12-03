import '../models.dart';

/// اتجاه الهيكل المؤكد لكل شمعة: +1 صاعد، -1 هابط، 0 غير محسوم.
/// لا تُعتمد القمة/القاع إلا بعد k شموع لاحقة، فلا تُستخدم بيانات مستقبلية.
List<int> zStructureStates(List<Candle> c, {int k = 5}) {
  final states = List<int>.filled(c.length, 0);
  if (k < 1 || c.length < 2 * k + 10) return states;
  final highs = <double>[];
  final lows = <double>[];
  var state = 0;
  for (var t = 0; t < c.length; t++) {
    final pivot = t - k;
    if (pivot >= k) {
      var isHigh = true, isLow = true;
      for (var j = pivot - k; j <= t; j++) {
        if (c[j].high > c[pivot].high) isHigh = false;
        if (c[j].low < c[pivot].low) isLow = false;
      }
      if (isHigh) highs.add(c[pivot].high);
      if (isLow) lows.add(c[pivot].low);
      if (highs.length >= 2 && lows.length >= 2) {
        if (highs.last > highs[highs.length - 2] &&
            lows.last > lows[lows.length - 2]) {
          state = 1;
        } else if (highs.last < highs[highs.length - 2] &&
            lows.last < lows[lows.length - 2]) {
          state = -1;
        }
      }
    }
    states[t] = state;
  }
  return states;
}
