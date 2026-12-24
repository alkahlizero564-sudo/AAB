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

  /// حالة الاتجاه الصاعد/الهابط للخط مع هستيريسيس لمنع وميض اللون الكاذب.
  final List<bool> bullish;

  /// إشارات دخول مؤكدة عالية الاحتمال: +1 شراء، -1 بيع، 0 بدون إشارة.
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
/// يشمل الذيل الجاري مثل HH كي يصل إلى آخر شمعة ويتحدث معها.
/// لذلك قد تتذبذب قيمة الشمعة الأخيرة حتى إغلاقها؛ لا ينظر إلى المستقبل.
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
  const lookback = 10;
  const persistBars = 4;
  const scoreAlpha = 0.40;
  const slopeDeadbandAtr = 0.03;
  const signalScoreThreshold = 8.0;
  final scale = math.sqrt(lookback);

  // تطبيع ميل كل خط بـ ATR، ثم ذاكرة تتكيف مع كفاءة EPRO:
  // استجابة أسرع في الاتجاه الواضح (كفاءة عالية) وتخميد أقوى في التذبذب (كفاءة منخفضة).
  for (var i = lookback; i < n; i++) {
    final a = atrV[i];
    final er = eproResult.efficiencyRatio[i];
    if (!a.isFinite || a <= 0 || !er.isFinite) continue;
    final efficiency = er.clamp(0.0, 1.0).toDouble();
    final lambda = 0.90 - (0.90 - 0.50) * efficiency;
    for (var j = 0; j < sourceLines.length; j++) {
      final values = sourceLines[j];
      if (!values[i].isFinite || !values[i - lookback].isFinite) continue;
      final x = _weTanh((values[i] - values[i - lookback]) / (a * scale));
      final previous = memory[j][i - 1];
      memory[j][i] = previous.isFinite
          ? lambda * previous + (1 - lambda) * x
          : x;
    }
  }

  // C3 Adaptive Gate: توافق اتجاهي + اتساق الخطوط + استمرارية + عقوبة انعكاس + تنعيم.
  var previousScore = double.nan;
  var currentBullish = true;
  var hasTrendInit = false;
  var armed = 0;
  for (var i = lookback + persistBars - 1; i < n; i++) {
    var allFinite = true;
    for (var k = i - persistBars + 1; k <= i; k++) {
      if (!_weAllFinite(memory, k)) {
        allFinite = false;
        break;
      }
    }
    if (!allFinite) continue;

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
    if (frValue.isFinite && atrV[i].isFinite) {
      line[i] = frValue + 0.8 * atrV[i] * (score[i] / 100);
      if (i > 0 && line[i - 1].isFinite) {
        final slope = line[i] - line[i - 1];
        final deadband = slopeDeadbandAtr * atrV[i];
        if (!hasTrendInit) {
          currentBullish = slope >= 0;
          hasTrendInit = true;
        } else if (slope > deadband) {
          currentBullish = true;
        } else if (slope < -deadband) {
          currentBullish = false;
        }
      } else if (!hasTrendInit) {
        currentBullish = score[i] >= 0;
        hasTrendInit = true;
      }
      bullish[i] = currentBullish;

      if (smoothedScore <= 0 && armed == 1) armed = 0;
      if (smoothedScore >= 0 && armed == -1) armed = 0;
      if (prevSmoothed.isFinite) {
        if (armed != 1 &&
            smoothedScore >= signalScoreThreshold &&
            prevSmoothed < signalScoreThreshold &&
            currentBullish &&
            candles[i].close > candles[i].open) {
          signals[i] = 1;
          armed = 1;
        } else if (armed != -1 &&
            smoothedScore <= -signalScoreThreshold &&
            prevSmoothed > -signalScoreThreshold &&
            !currentBullish &&
            candles[i].close < candles[i].open) {
          signals[i] = -1;
          armed = -1;
        }
      }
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
