import 'dart:math' as math;

import '../models.dart';
import 'indicators.dart';
import 'pro.dart' show marketStructure;

/// أقل مسافة موحدة بين إشارات ZA في الشارت والاختبار والتنبيهات.
const int zaSignalGap = 3;
const int zaTrendSmoothPeriod = 20;
const int zaFastMaPeriod = 8;
const int zaSlowMaPeriod = 21;
const int zaFourierWindow = 24;
const int zaPriceTriggerEmaPeriod = 20;
const int zaDirectionGateEmaPeriod = 50;
const int zaDirectionSlopeBars = 5;

class ZaProfile {
  final int fastMaPeriod;
  final int slowMaPeriod;
  final int fourierWindow;
  final int triggerEmaPeriod;
  final int directionEmaPeriod;
  final int directionSlopeBars;
  final int trendSlopeBars;
  final int signalGap;
  final int sweepLookback;
  final int atrPeriod;
  final int structureLookback;
  final int vwmaPeriod;
  final int maxHold;

  const ZaProfile({
    required this.fastMaPeriod,
    required this.slowMaPeriod,
    required this.fourierWindow,
    required this.triggerEmaPeriod,
    required this.directionEmaPeriod,
    required this.directionSlopeBars,
    required this.trendSlopeBars,
    required this.signalGap,
    required this.sweepLookback,
    required this.atrPeriod,
    required this.structureLookback,
    required this.vwmaPeriod,
    required this.maxHold,
  });

  static const base = ZaProfile(
    fastMaPeriod: zaFastMaPeriod,
    slowMaPeriod: zaSlowMaPeriod,
    fourierWindow: zaFourierWindow,
    triggerEmaPeriod: zaPriceTriggerEmaPeriod,
    directionEmaPeriod: zaDirectionGateEmaPeriod,
    directionSlopeBars: zaDirectionSlopeBars,
    trendSlopeBars: 3,
    signalGap: zaSignalGap,
    sweepLookback: 15,
    atrPeriod: 14,
    structureLookback: 180,
    vwmaPeriod: 20,
    maxHold: 100,
  );

  static const h4 = ZaProfile(
    fastMaPeriod: 48,
    slowMaPeriod: 126,
    fourierWindow: 144,
    triggerEmaPeriod: 120,
    directionEmaPeriod: 300,
    directionSlopeBars: 30,
    trendSlopeBars: 18,
    signalGap: 18,
    sweepLookback: 90,
    atrPeriod: 84,
    structureLookback: 1080,
    vwmaPeriod: 120,
    maxHold: 600,
  );

  static ZaProfile forTimeframe(String timeframe) =>
      timeframe == '4h' ? h4 : base;
}

ZaProfile zaProfileForTimeframe(String timeframe) =>
    ZaProfile.forTimeframe(timeframe);

/// مكوّنات ZA السببية؛ تتبدل أطوال النوافذ إلى النسخة المختبرة عند H4.
class ZaSignalModel {
  final List<double> smooth, fastMa, slowMa, ema20, ema50;
  final List<int> trend, pvtTrend;
  const ZaSignalModel(
    this.smooth,
    this.fastMa,
    this.slowMa,
    this.trend,
    this.pvtTrend,
    this.ema20,
    this.ema50,
  );
}

ZaSignalModel buildZaSignalModel(
  List<Candle> candles, {
  String timeframe = '1d',
}) {
  final profile = zaProfileForTimeframe(timeframe);
  final n = candles.length;
  final close = [for (final c in candles) c.close];
  final fast = sma(close, profile.fastMaPeriod);
  final slow = sma(close, profile.slowMaPeriod);
  final ema20 = ema(close, profile.triggerEmaPeriod);
  final ema50 = ema(close, profile.directionEmaPeriod);
  final smooth = List<double>.filled(n, double.nan);
  final pvt = List<double>.filled(n, 0);
  final pvtTrend = List<int>.filled(n, 0);
  final trend = List<int>.filled(n, 0);
  final volumePrefix = List<double>.filled(n + 1, 0);

  for (var i = 0; i < n; i++) {
    final v = candles[i].volume;
    volumePrefix[i + 1] = volumePrefix[i] + (v.isFinite && v > 0 ? v : 0);
    smooth[i] = _zaFourierSmooth(close, i, window: profile.fourierWindow);
    if (i > 0) {
      final prev = close[i - 1];
      final vNow = candles[i].volume;
      if (prev.isFinite && prev.abs() > 1e-12 && vNow.isFinite && vNow > 0) {
        pvt[i] = pvt[i - 1] + ((close[i] - prev) / prev) * vNow;
      } else {
        pvt[i] = pvt[i - 1];
      }
    }
    if (i >= 8) {
      final first = i - 8;
      final hasVolume = volumePrefix[i + 1] - volumePrefix[first] > 0;
      final pvtDelta = pvt[i] - pvt[first];
      if (hasVolume && pvtDelta > 0) pvtTrend[i] = 1;
      if (hasVolume && pvtDelta < 0) pvtTrend[i] = -1;
    }
    if (i >= profile.trendSlopeBars &&
        fast[i].isFinite &&
        slow[i].isFinite &&
        smooth[i].isFinite &&
        smooth[i - profile.trendSlopeBars].isFinite) {
      if (close[i] > smooth[i] &&
          fast[i] > slow[i] &&
          smooth[i] > smooth[i - profile.trendSlopeBars]) {
        trend[i] = 1;
      } else if (close[i] < smooth[i] &&
          fast[i] < slow[i] &&
          smooth[i] < smooth[i - profile.trendSlopeBars]) {
        trend[i] = -1;
      }
    }
  }
  return ZaSignalModel(smooth, fast, slow, trend, pvtTrend, ema20, ema50);
}

/// نافذة DFT متحركة، لا تستخدم إلا قيم الإغلاق المتاحة عند [i].
double _zaFourierSmooth(
  List<double> values,
  int i, {
  int window = zaFourierWindow,
  int harmonics = 3,
}) {
  final first = math.max(0, i - window + 1).toInt();
  final size = i - first + 1;
  if (size < 4) return values[i];
  var mean = 0.0;
  for (var j = first; j <= i; j++) {
    if (!values[j].isFinite) return double.nan;
    mean += values[j];
  }
  mean /= size;
  var result = mean;
  final maxHarmonic = math.min(harmonics, (size - 1) ~/ 2).toInt();
  for (var k = 1; k <= maxHarmonic; k++) {
    var cosine = 0.0, sine = 0.0;
    for (var j = 0; j < size; j++) {
      final angle = 2 * math.pi * k * j / size;
      final centered = values[first + j] - mean;
      cosine += centered * math.cos(angle);
      sine += centered * math.sin(angle);
    }
    final endAngle = 2 * math.pi * k * (size - 1) / size;
    result +=
        2 / size * (cosine * math.cos(endAngle) + sine * math.sin(endAngle));
  }
  return result;
}

/// نتيجة مؤشر ZA بعد تأكيد الشمعة المغلقة وتوافق السعر والاتجاه والزخم.
class ZaResult {
  final List<ChartMark> marks;
  final int signal; // إشارة آخر شمعة مغلقة فقط: +1 شراء، -1 بيع، 0 لا إشارة
  final int buyCount;
  final int sellCount;
  final int latestBias;
  final int latestTs;
  final String status;

  const ZaResult({
    required this.marks,
    required this.signal,
    required this.buyCount,
    required this.sellCount,
    required this.latestBias,
    required this.latestTs,
    required this.status,
  });
}

/// يختبر آخر [scanBars] شمعة مغلقة فقط؛ لا يستخدم أي شموع مستقبلية.
/// على H4 يستخدم الملف الزمني المختبر المكافئ لـD1؛ لا توجد مرشحات اختيارية.
/// القواعد الأساسية ثابتة، ووزن PVT معطّل.
ZaResult analyzeZa(
  List<Candle> candles, {
  String timeframe = '1d',
  int scanBars = 240,
}) {
  final profile = zaProfileForTimeframe(timeframe);
  const empty = ZaResult(
    marks: [],
    signal: 0,
    buyCount: 0,
    sellCount: 0,
    latestBias: 0,
    latestTs: 0,
    status: 'بيانات غير كافية',
  );
  if (candles.length < 60) return empty;

  // نتجاهل آخر شمعة لأنها قد تكون ما زالت تتكوّن، وبذلك لا تظهر إشارات
  // متغيرة داخل الشمعة الحية.
  final lastClosed = candles.length - 2;
  if (lastClosed < 40) return empty;
  final first = math.max(40, lastClosed - scanBars + 1).toInt();
  final model = buildZaSignalModel(candles, timeframe: timeframe);
  final marks = <ChartMark>[];
  var lastMarkIndex = -100000;

  for (var i = first; i <= lastClosed; i++) {
    final bias = zaSignalAt(
      candles,
      i,
      timeframe: timeframe,
      signalModel: model,
    );
    if (bias == 0) continue;

    // منع تكدس العلامات على تحركات متقاربة جداً.
    if (i - lastMarkIndex < profile.signalGap) continue;
    marks.add(ChartMark(candles[i].ts, bias, 'ZA'));
    lastMarkIndex = i;
  }

  final buys = marks.where((m) => m.bias > 0).length;
  final sells = marks.length - buys;
  final latest = marks.isEmpty ? null : marks.last;
  final currentSignal = latest != null && latest.ts == candles[lastClosed].ts
      ? latest.bias
      : 0;
  final status = currentSignal > 0
      ? 'ZA: شراء مؤكد عند آخر شمعة مغلقة'
      : currentSignal < 0
      ? 'ZA: بيع مؤكد عند آخر شمعة مغلقة'
      : 'لا توجد إشارة ZA على آخر شمعة مغلقة';
  final filterLabel =
      'EMA${profile.triggerEmaPeriod} + بوابة EMA${profile.directionEmaPeriod} • PVT=0';

  return ZaResult(
    marks: marks,
    signal: currentSignal,
    buyCount: buys,
    sellCount: sells,
    latestBias: latest?.bias ?? 0,
    latestTs: latest?.ts ?? 0,
    status: '$status • $filterLabel • تاريخياً: $buys شراء / $sells بيع',
  );
}

/// الإشارة بعد إغلاق [i] فقط: عبور الإغلاق مع بوابة الاتجاه وميل EMA.
/// لا يحتسب PVT ولا يطبق مرشحات اختيارية.
int zaSignalAt(
  List<Candle> candles,
  int i, {
  String timeframe = '1d',
  ZaSignalModel? signalModel,
}) {
  final profile = zaProfileForTimeframe(timeframe);
  if (i < 40 || i >= candles.length) return 0;
  final bar = candles[i];
  if (!bar.open.isFinite ||
      !bar.close.isFinite ||
      !bar.high.isFinite ||
      !bar.low.isFinite ||
      bar.high < bar.low)
    return 0;

  final model = signalModel ??
      buildZaSignalModel(candles.sublist(0, i + 1), timeframe: timeframe);
  if (i >= model.smooth.length ||
      i >= model.fastMa.length ||
      i >= model.slowMa.length ||
      i >= model.trend.length ||
      i >= model.ema20.length ||
      i >= model.ema50.length ||
      i < profile.directionSlopeBars)
    return 0;
  final fast = model.fastMa[i];
  final slow = model.slowMa[i];
  final ema20Now = model.ema20[i], ema20Prev = model.ema20[i - 1];
  final ema50Now = model.ema50[i];
  final ema50Past = model.ema50[i - profile.directionSlopeBars];
  if (![
    fast,
    slow,
    ema20Now,
    ema20Prev,
    ema50Now,
    ema50Past,
  ].every((v) => v.isFinite))
    return 0;

  final upCross = candles[i - 1].close <= ema20Prev && bar.close > ema20Now;
  final downCross = candles[i - 1].close >= ema20Prev && bar.close < ema20Now;
  if (upCross == downCross) return 0;
  final bias = upCross ? 1 : -1;
  final ema50Gate = bias > 0
      ? bar.close > ema50Now && ema50Now > ema50Past
      : bar.close < ema50Now && ema50Now < ema50Past;
  if (!ema50Gate) return 0;

  final alignedTrend = model.trend[i];

  var priorHigh = -double.infinity, priorLow = double.infinity;
  final patternFrom = math.max(0, i - profile.sweepLookback).toInt();
  for (var j = patternFrom; j < i; j++) {
    priorHigh = math.max(priorHigh, candles[j].high);
    priorLow = math.min(priorLow, candles[j].low);
  }
  final priceBreak = bias > 0 ? bar.close > priorHigh : bar.close < priorLow;

  // Confluence score: trigger, trend/MAs, candle, price pattern and structure.
  var score = 1.35;
  if (alignedTrend == bias) {
    score += 0.85;
  } else if (alignedTrend == -bias) {
    score -= 0.45;
  }
  if ((bias > 0 && fast > slow) || (bias < 0 && fast < slow)) {
    score += 0.35;
  } else {
    score -= 0.25;
  }
  // مساهمة PVT معطلة عمداً في هذه النسخة.
  if (priceBreak) score += 0.25;
  if (_strongDirectionalClose(bar, bias)) score += 0.45;

  final structure = marketStructure(
    candles.sublist(
      math.max(0, i - profile.structureLookback).toInt(),
      i + 1,
    ),
  );
  if (structure.breakDir == bias) {
    score += structure.choch ? 0.55 : 0.35;
  } else if (structure.breakDir == -bias) {
    score -= 0.35;
  }
  return score >= 2.0 ? bias : 0;
}

/// اتجاه ZA السببي للتوافق مع محفّز EMA وبوابة الاتجاه الخاصة بالفريم.
/// لا ينسخ هذا الحساب شفرة ProfitAlgo أو إعداداته الداخلية.
List<int> zaSmoothedTrendStates(
  List<Candle> candles, {
  int period = zaTrendSmoothPeriod,
  String timeframe = '1d',
}) {
  // يحتفظ بالمعامل للتوافق مع المستدعين السابقين؛ طول النافذة الجديدة محدد
  // في إعدادات ZA حتى تتطابق الإشارات بين الشارت والاختبار والتنبيهات.
  assert(period > 0);
  if (candles.isEmpty) return const [];
  return buildZaSignalModel(candles, timeframe: timeframe).trend;
}

/// جسم واضح وإغلاق قرب طرف الشمعة لتأكيد شمعة رفض ذات زخم.
bool _strongDirectionalClose(Candle bar, int bias) {
  final range = bar.high - bar.low;
  if (!range.isFinite || range <= 0) return false;
  final bodyRatio = (bar.close - bar.open).abs() / range;
  final closePosition = (bar.close - bar.low) / range;
  return bias > 0
      ? bodyRatio >= 0.5 && closePosition >= 0.7
      : bodyRatio >= 0.5 && closePosition <= 0.3;
}
