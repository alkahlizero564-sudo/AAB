import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class HxResult {
  /// الخط الأحمر المتحرك (خط الأساس من EPRO و HH).
  final List<double> redLine;

  /// الخط الأخضر المتحرك (السريع من FR و HH).
  final List<double> greenLine;

  /// إشارات التقاطع: +1 شراء (الأخضر فوق الأحمر)، -1 بيع (الأخضر تحت الأحمر)، 0 لا إشارة.
  final List<int> signals;

  const HxResult({
    required this.redLine,
    required this.greenLine,
    required this.signals,
  });
}

/// يبني مؤشر HX من دمج HH و FR و EPRO كخطين متحركين (أخضر وأحمر).
///
/// - الخط الأخضر (السريع): 0.70 × FR + 0.30 × HH
/// - الخط الأحمر (الأساس): 0.45 × EPRO + 0.55 × HH
/// - تقاطع الأخضر فوق الأحمر بهامش 0.12 × ATR14 => إشارة شراء (+1)
/// - تقاطع الأخضر تحت الأحمر بهامش 0.12 × ATR14 => إشارة بيع (-1)
HxResult buildHx(List<Candle> candles) {
  final n = candles.length;
  final redLine = List<double>.filled(n, double.nan);
  final greenLine = List<double>.filled(n, double.nan);
  final signals = List<int>.filled(n, 0);

  if (n < 35) {
    return HxResult(
      redLine: redLine,
      greenLine: greenLine,
      signals: signals,
    );
  }

  final epro = buildEpro(candles, includeLastCandle: true).average;
  final fr = buildFr(candles, includeLastCandle: true).average;
  final hh = hhSeries(candles);
  final atrV = atr(candles, 14);

  const bandAtr = 0.12;
  const minGap = 10;
  var state = 0; // +1: bullish (green above red), -1: bearish (green below red)
  var lastFlip = -999;

  for (var i = 0; i < n; i++) {
    final e = epro[i];
    final f = fr[i];
    final h = hh[i];
    final a = atrV[i];
    if (!e.isFinite || !f.isFinite || !h.isFinite || !a.isFinite || a <= 0) {
      continue;
    }

    final green = 0.70 * f + 0.30 * h;
    final red = 0.45 * e + 0.55 * h;
    greenLine[i] = green;
    redLine[i] = red;

    final band = bandAtr * a;
    if (state == 0) {
      state = green >= red ? 1 : -1;
    } else if ((i - lastFlip) >= minGap) {
      if (state == -1 && (green - red) > band) {
        state = 1;
        signals[i] = 1;
        lastFlip = i;
      } else if (state == 1 && (red - green) > band) {
        state = -1;
        signals[i] = -1;
        lastFlip = i;
      }
    }
  }

  return HxResult(
    redLine: redLine,
    greenLine: greenLine,
    signals: signals,
  );
}
