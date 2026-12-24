import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';
import 'indicators.dart';

class WeResult {
  /// درجة توافق WE الموقعة ضمن المجال [-100, 100] تقريباً على كل شمعة.
  /// قد تتغير قيمة الذيل الحي حتى إغلاق الشمعة.
  final List<double> score;

  /// خط يتتبع FR: FR + 0.8 × ATR14 × score/100.
  /// الإسقاط للعرض فقط؛ الدرجة ليست احتمال ربح.
  final List<double> line;

  /// حالة الاتجاه الصاعد/الهابط للخط متزامنة مع موجة الإشارة المؤكدة لمنع وميض اللون الكاذب.
  final List<bool> bullish;

  /// إشارات دخول مؤكدة ومتناوبة عالية الاحتمال: +1 شراء، -1 بيع، 0 بدون إشارة.
  final List<int> signals;

  const WeResult({
    required this.score,
    required this.line,
    required this.bullish,
    required this.signals,
  });
}

/// يحسب WE من EPRO وFR وHH الموجودة على قائمة الشموع الممرّرة.
/// لا يقرأ tf أو مدة الشمعة؛ لذا يعمل على أي إطار زمني له بيانات كافية.
/// يشمل الذيل الجاري مثل HH كي يصل إلى آخر شمعة ويتحدث معها، مع مزامنة لون الخط
/// وإشارات الدخول المتناوبة بهامش ارتداد ATR وفلتر عدم مطاردة.
WeResult buildWe(List<Candle> candles) {
  final n = candles.length;
  final score = List<double>.filled(n, double.nan);
  final line = List<double>.filled(n, double.nan);
  final bullish = List<bool>.filled(n, true);
  final signals = List<int>.filled(n, 0);
  if (n < 40) {
    return WeResult(
      score: score,
      line: line,
      bullish: bullish,
      signals: signals,
    );
  }

  final eproResult = buildEpro(candles, includeLastCandle: true);
  final frResult = buildFr(candles, includeLastCandle: true);
  final hh = hhSeries(candles);
  final atrV = atr(candles, 14);
  final sourceLines = [eproResult.average, frResult.average, hh];
  final memory = List.generate(3, (_) => List<double>.filled(n, double.nan));
  const shortLookback = 3;
  const longLookback = 8;
  const persistBars = 2;
  const scoreAlpha = 0.45;
  const signalScoreThreshold = 0.8;
  const reversalBandAtr = 0.20;
  const minSignalGap = 8;
  final shortScale = math.sqrt(shortLookback);
  final longScale = math.sqrt(longLookback);

  // تطبيع ميل كل خط بـ ATR على أفقين (قصير + متوسط) لالتقاط الانعكاس الصاعد/الهابط مبكراً،
  // ثم ذاكرة تتكيف مع كفاءة EPRO: استجابة أسرع في الاتجاه الواضح وتخميد في التذبذب.
  for (var i = longLookback; i < n; i++) {
    final a = atrV[i];
    final er = eproResult.efficiencyRatio[i];
    if (!a.isFinite || a <= 0 || !er.isFinite) continue;
    final efficiency = er.clamp(0.0, 1.0).toDouble();
    final lambda = 0.65 - (0.65 - 0.25) * efficiency;
    for (var j = 0; j < sourceLines.length; j++) {
      final values = sourceLines[j];
      if (!values[i].isFinite ||
          !values[i - shortLookback].isFinite ||
          !values[i - longLookback].isFinite) {
        continue;
      }
      final shortSlope = _weTanh(
        (values[i] - values[i - shortLookback]) / (a * shortScale),
      );
      final longSlope = _weTanh(
        (values[i] - values[i - longLookback]) / (a * longScale),
      );
      final x = 0.75 * shortSlope + 0.25 * longSlope;
      final previous = memory[j][i - 1];
      memory[j][i] = previous.isFinite
          ? lambda * previous + (1 - lambda) * x
          : x;
    }
  }

  // C3 Adaptive Gate: توافق اتجاهي + اتساق الخطوط + استمرارية + عقوبة انعكاس + تنعيم.
  var previousScore = double.nan;
  var previousLine = double.nan;
  var state = 0;
  var lastSignalIndex = -999;
  var peakLine = -double.maxFinite;
  var troughLine = double.maxFinite;
  var smartBullish = true;
  var smartInitialized = false;
  var smartPeak = -double.maxFinite;
  var smartTrough = double.maxFinite;

  for (var i = longLookback + persistBars - 1; i < n; i++) {
    var allFinite = true;
    for (var k = i - persistBars + 1; k <= i; k++) {
      if (!_weAllFinite(memory, k)) {
        allFinite = false;
        break;
      }
    }
    if (!allFinite) {
      if (smartInitialized) bullish[i] = smartBullish;
      continue;
    }

    final current = [for (var j = 0; j < 3; j++) memory[j][i]];
    final previous = [for (var j = 0; j < 3; j++) memory[j][i - 1]];
    final mean = (current[0] + current[1] + current[2]) / 3;
    final double rawScore;
    if (mean == 0) {
      rawScore = 0.0;
    } else {
      final direction = mean > 0 ? 1.0 : -1.0;
      var persistence = 0.0;
      for (var k = i - persistBars + 1; k <= i; k++) {
        final rollingMean =
            (memory[0][k] + memory[1][k] + memory[2][k]) / 3;
        if ((rollingMean > 0 ? 1.0 : (rollingMean < 0 ? -1.0 : 0.0)) ==
            direction) {
          persistence += 1 / persistBars;
        }
      }
      var dispersionSquared = 0.0;
      var reversal = 0.0;
      var denominator = 1e-8;
      for (var j = 0; j < 3; j++) {
        final delta = current[j] - mean;
        dispersionSquared += delta * delta / 3;
        final product = current[j] * previous[j];
        if (product < 0) reversal += -product;
        denominator += current[j] * current[j];
      }
      final dispersion = math.sqrt(dispersionSquared);
      final agreement =
          math.max(0.0, 1 - dispersion / (mean.abs() + 1e-6)).toDouble();
      final er = eproResult.efficiencyRatio[i].clamp(0.0, 1.0).toDouble();
      final erGate = 0.12 + 0.88 * math.pow(er, 1.4);
      rawScore = 100 * mean * agreement * persistence *
          math.exp(-reversal / denominator) * erGate;
    }

    final prevSmoothed = previousScore;
    final smoothedScore = previousScore.isFinite
        ? scoreAlpha * rawScore + (1 - scoreAlpha) * previousScore
        : rawScore;
    previousScore = smoothedScore;
    score[i] = smoothedScore;

    final frValue = frResult.average[i];
    final a = atrV[i];
    if (frValue.isFinite && a.isFinite && a > 0) {
      final currentLine = frValue + 0.8 * a * (score[i] / 100);
      line[i] = currentLine;

      if (state == 0) {
        state = smoothedScore >= 0 ? 1 : -1;
        peakLine = currentLine;
        troughLine = currentLine;
      } else if (state == 1) {
        if (currentLine > peakLine) peakLine = currentLine;
      } else {
        if (currentLine < troughLine) troughLine = currentLine;
      }

      final close = candles[i].close;
      final lineRising = previousLine.isFinite && currentLine > previousLine;
      final lineFalling = previousLine.isFinite && currentLine < previousLine;

      if (prevSmoothed.isFinite && (i - lastSignalIndex) >= minSignalGap) {
        if (state == -1 &&
            smoothedScore >= signalScoreThreshold &&
            (lineRising || smoothedScore > prevSmoothed) &&
            (currentLine - troughLine) >= reversalBandAtr * a &&
            close > currentLine) {
          state = 1;
          signals[i] = 1;
          lastSignalIndex = i;
          peakLine = currentLine;
        } else if (state == 1 &&
            smoothedScore <= -signalScoreThreshold &&
            (lineFalling || smoothedScore < prevSmoothed) &&
            (peakLine - currentLine) >= reversalBandAtr * a &&
            close < currentLine) {
          state = -1;
          signals[i] = -1;
          lastSignalIndex = i;
          troughLine = currentLine;
        }
      }

      // تلوين ذكي متكيف مع كفاءة السوق: يتبع اتجاه الخط الحقيقي فوراً في الانعكاسات
      // ويتجاهل الاهتزازات المجهرية العابرة في التذبذب لمنع الوميض الكاذب.
      final efficiency = eproResult.efficiencyRatio[i].clamp(0.0, 1.0).toDouble();
      final smartBand = (0.04 + 0.12 * (1.0 - efficiency)) * a;
      if (!smartInitialized) {
        smartBullish = previousLine.isFinite
            ? currentLine >= previousLine
            : smoothedScore >= 0;
        smartPeak = currentLine;
        smartTrough = currentLine;
        smartInitialized = true;
      } else if (smartBullish) {
        if (currentLine > smartPeak) smartPeak = currentLine;
        if (lineFalling && (smartPeak - currentLine) >= smartBand) {
          smartBullish = false;
          smartTrough = currentLine;
        }
      } else {
        if (currentLine < smartTrough) smartTrough = currentLine;
        if (lineRising && (currentLine - smartTrough) >= smartBand) {
          smartBullish = true;
          smartPeak = currentLine;
        }
      }

      bullish[i] = smartBullish;
      previousLine = currentLine;
    } else if (smartInitialized) {
      bullish[i] = smartBullish;
    }
  }
  return WeResult(
    score: score,
    line: line,
    bullish: bullish,
    signals: signals,
  );
}

bool _weAllFinite(List<List<double>> values, int i) =>
    values.every((series) => series[i].isFinite);

double _weTanh(double value) {
  if (value >= 20) return 1;
  if (value <= -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}
