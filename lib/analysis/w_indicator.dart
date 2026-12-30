import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class WResult {
  /// الخط الأخضر السريع (Efficiency-Weighted Harmonic Fusion).
  final List<double> fastLine;

  /// الخط الأحمر البطيء (Consensus-Gravity Adaptive Line).
  final List<double> slowLine;

  /// إشارات التقاطع: +1 عندما يتقاطع الأخضر فوق الأحمر، -1 تحته، 0 لا تقاطع.
  final List<int> signals;

  const WResult({
    required this.fastLine,
    required this.slowLine,
    required this.signals,
  });
}

/// يحسب مؤشر W (الخطين المتحركين الأخضر والأحمر) من HH وFR وEPRO.
/// لا ينظر إلى المستقبل ويعمل على أي إطار زمني له 45 شمعة فأكثر.
WResult buildW(List<Candle> candles) {
  final n = candles.length;
  final fastLine = List<double>.filled(n, double.nan);
  final slowLine = List<double>.filled(n, double.nan);
  final signals = List<int>.filled(n, 0);
  if (n < 45) {
    return WResult(fastLine: fastLine, slowLine: slowLine, signals: signals);
  }

  final eproResult = buildEpro(candles, includeLastCandle: true);
  final frResult = buildFr(candles, includeLastCandle: true);
  final hh = hhSeries(candles);
  final atrV = atr(candles, 14);

  final epro = eproResult.average;
  final erEpro = eproResult.efficiencyRatio;
  final fr = frResult.average;
  final erFr = frResult.efficiencyRatio;

  var prevFast = double.nan;
  var prevSlow = double.nan;
  var prevBlend = double.nan;
  var state = 0;
  var lastSigI = -999;

  for (var i = 0; i < n; i++) {
    final a = atrV[i];
    if (!hh[i].isFinite ||
        !fr[i].isFinite ||
        !epro[i].isFinite ||
        !a.isFinite ||
        a <= 0) {
      continue;
    }

    // الخط الأخضر السريع (منخفض التأخير): دمج ER + إسقاط زخم + تسريع سرعة Blend
    final ef = erFr[i].isFinite ? erFr[i] : 0.3;
    final ee = erEpro[i].isFinite ? erEpro[i] : 0.3;
    final wFr = 0.30 + ef * ef;
    final wHh = 0.30 + 0.5 * (ef + ee);
    final wEp = 0.05 + 0.4 * ee * ee;
    final blend = (wFr * fr[i] + wHh * hh[i] + wEp * epro[i]) / (wFr + wHh + wEp);
    final vel = prevBlend.isFinite ? (blend - prevBlend) : 0.0;
    prevBlend = blend;
    final lead = 0.55 * a * _wTanh((fr[i] - epro[i]) / a);
    final fastTarget = blend + lead + 0.45 * vel;
    prevFast = prevFast.isFinite ? (0.45 * fastTarget + 0.55 * prevFast) : fastTarget;
    fastLine[i] = prevFast;

    // الخط الأحمر البطيء: جاذبية الإجماع الأسرع استجابة نحو EPRO في التذبذب
    final vals = [hh[i], fr[i], epro[i]]..sort();
    final med = vals[1];
    final spread = (vals[2] - vals[0]) / a;
    final consensus = math.exp(-0.9 * spread);
    final slowTarget = consensus * (0.55 * fr[i] + 0.45 * med) +
        (1.0 - consensus) * epro[i];
    final alpha = 0.20 + 0.50 * consensus;
    prevSlow = prevSlow.isFinite ? (alpha * slowTarget + (1.0 - alpha) * prevSlow) : slowTarget;
    slowLine[i] = prevSlow;

    // فلتر منع التذبذب: كفاءة ER >= 0.20، هامش ارتداد 0.18×ATR، وتباعد 10 شمعات
    if (i >= 45 && (erFr[i].isFinite ? erFr[i] : 0.0) >= 0.20 && (i - lastSigI) >= 10) {
      final band = 0.18 * a;
      if (state <= 0 && fastLine[i] > slowLine[i] + band) {
        state = 1;
        signals[i] = 1;
        lastSigI = i;
      } else if (state >= 0 && fastLine[i] < slowLine[i] - band) {
        state = -1;
        signals[i] = -1;
        lastSigI = i;
      }
    }
  }

  return WResult(fastLine: fastLine, slowLine: slowLine, signals: signals);
}

double _wTanh(double value) {
  if (value > 20.0) return 1.0;
  if (value < -20.0) return -1.0;
  final e2 = math.exp(2.0 * value);
  return (e2 - 1.0) / (e2 + 1.0);
}
