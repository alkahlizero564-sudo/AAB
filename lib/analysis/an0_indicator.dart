import 'dart:math' as math;

import '../models.dart';
import 'epro_indicator.dart';
import 'fr_indicator.dart';

const int an0AtrPeriod = 14;
const int an0SwingBars = 8;
const int an0MaxHoldBars = 48; // 24 ساعة على M30.
const int an0CooldownBars = 4;
const double an0StopBufferAtr = 0.20;
const double an0MinRiskAtr = 0.50;
const double an0MaxRiskAtr = 1.80;

/// صفقة بحثية مرسومة على الشارت؛ ليست أمرًا مرسلًا إلى وسيط.
class An0Trade {
  final int signalIndex;
  final int entryIndex;
  final double entry;
  final double stop;
  final double target;
  final double risk;
  int exitIndex = -1;
  String exitReason = '';

  An0Trade({
    required this.signalIndex,
    required this.entryIndex,
    required this.entry,
    required this.stop,
    required this.target,
    required this.risk,
  });
}

class An0Result {
  final List<double> eproAverage;
  final List<double> frAverage;
  final List<An0Trade> trades;

  const An0Result(this.eproAverage, this.frAverage, this.trades);
}

/// AN0 التجريبي للذهب M30:
/// FR يعبر فوق EPRO، وEPRO صاعد مقارنة بثلاث شمعات سابقة، والإغلاق فوق EPRO
/// وعلى شمعة صاعدة. تُستبعد الشمعة الحية؛ الدخول الافتراضي عند افتتاح الشمعة
/// التالية، مع وقف قاع 8 شموع سابقة ناقص 0.20 ATR وهدف 1R.
/// لا يعتمد هذا الإصدار على هيكل السوق، ولا ينشئ أوامر تداول حقيقية.
An0Result buildAn0(List<Candle> candles) {
  final n = candles.length;
  if (n == 0) return const An0Result([], [], []);

  final epro = buildEpro(candles).average;
  final fr = buildFr(candles).average;
  final atr = _an0Atr(candles);
  final signals = List<bool>.filled(n, false);
  final stops = List<double>.filled(n, double.nan);
  final completedEnd = n - 2; // آخر عنصر قد يكون الشمعة الحية.
  if (completedEnd < 3) return An0Result(epro, fr, const []);

  for (var i = an0SwingBars; i <= completedEnd; i++) {
    if (!epro[i].isFinite || !epro[i - 3].isFinite ||
        !epro[i - 1].isFinite || !fr[i].isFinite || !fr[i - 1].isFinite ||
        !atr[i].isFinite || atr[i] <= 0) {
      continue;
    }
    final crossUp = fr[i] > epro[i] && fr[i - 1] <= epro[i - 1];
    final eproRising = epro[i] > epro[i - 3];
    final bullishClose = candles[i].close > epro[i] &&
        candles[i].close > candles[i].open;
    if (!crossUp || !eproRising || !bullishClose) continue;

    var priorLow = double.infinity;
    for (var j = i - an0SwingBars; j < i; j++) {
      priorLow = math.min(priorLow, candles[j].low);
    }
    final stop = priorLow - an0StopBufferAtr * atr[i];
    final riskAtSignal = candles[i].close - stop;
    if (!stop.isFinite || riskAtSignal < an0MinRiskAtr * atr[i] ||
        riskAtSignal > an0MaxRiskAtr * atr[i]) {
      continue;
    }
    signals[i] = true;
    stops[i] = stop;
  }

  final trades = <An0Trade>[];
  An0Trade? active;
  var cooldownUntil = -1;
  for (var i = 1; i < n; i++) {
    // A closed signal at i-1 becomes an entry at the next candle's open.
    if (active == null) {
      final signalIndex = i - 1;
      if (i < cooldownUntil || !signals[signalIndex]) continue;
      final entry = candles[i].open;
      final stop = stops[signalIndex];
      final risk = entry - stop;
      final signalAtr = atr[signalIndex];
      if (!entry.isFinite || !risk.isFinite || risk <= 0 ||
          !signalAtr.isFinite || risk > an0MaxRiskAtr * signalAtr) {
        continue;
      }
      active = An0Trade(
        signalIndex: signalIndex,
        entryIndex: i,
        entry: entry,
        stop: stop,
        target: entry + risk,
        risk: risk,
      );
      trades.add(active);
    }

    // Do not judge the final live candle's high/low as a completed outcome.
    if (active == null || i > completedEnd) continue;
    final bar = candles[i];
    String? reason;
    if (bar.open <= active.stop) {
      reason = 'وقف فجوة';
    } else if (bar.low <= active.stop) {
      reason = 'وقف'; // محافظ: الوقف قبل الهدف عند لمس الاثنين في الشمعة نفسها.
    } else if (bar.high >= active.target) {
      reason = 'هدف 1R';
    } else if (i - active.entryIndex >= an0MaxHoldBars - 1) {
      reason = 'انتهاء 24 ساعة';
    }
    if (reason != null) {
      active.exitIndex = i;
      active.exitReason = reason;
      active = null;
      cooldownUntil = i + an0CooldownBars;
    }
  }

  return An0Result(epro, fr, trades);
}

/// يطابق ATR البحثي لـAN0: Wilder EWMA بمعامل 1/14، بدءًا من TR لأول شمعة.
List<double> _an0Atr(List<Candle> candles) {
  final n = candles.length;
  final out = List<double>.filled(n, double.nan);
  if (n == 0) return out;
  var value = candles.first.high - candles.first.low;
  for (var i = 0; i < n; i++) {
    if (i > 0) {
      final current = candles[i];
      final previousClose = candles[i - 1].close;
      final tr = math.max(
        current.high - current.low,
        math.max((current.high - previousClose).abs(),
            (current.low - previousClose).abs()),
      );
      value = (value * (an0AtrPeriod - 1) + tr) / an0AtrPeriod;
    }
    if (i >= an0AtrPeriod - 1) out[i] = value;
  }
  return out;
}
