import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart' show hhSeries;

class WdResult {
  /// المتوسط المتساوي لخطوط EPRO وFR وHH، بمحاذاة الشموع.
  /// تكون قيمة الشمعة الحية NaN افتراضيًا.
  final List<double> average;

  const WdResult(this.average);
}

/// يبني WD كدمج متساوي للأجزاء الثلاثة على الشموع المغلقة افتراضيًا.
/// لا ينتج قيمة إلا عند توفر القيم الثلاث كلها، لتجنب ترجيح مؤشر على آخر.
WdResult buildWd(List<Candle> candles, {bool includeLastCandle = false}) {
  final count = includeLastCandle
      ? candles.length
      : (candles.length - 1).clamp(0, candles.length).toInt();
  final output = List<double>.filled(candles.length, double.nan);
  if (count == 0) return WdResult(output);

  final closed = candles.take(count).toList(growable: false);
  final epro = buildEpro(closed, includeLastCandle: true).average;
  final fr = buildFr(closed, includeLastCandle: true).average;
  final hh = hhSeries(closed);

  for (var i = 0; i < count; i++) {
    if (!epro[i].isFinite || !fr[i].isFinite || !hh[i].isFinite) continue;
    output[i] = (epro[i] + fr[i] + hh[i]) / 3.0;
  }
  return WdResult(output);
}
