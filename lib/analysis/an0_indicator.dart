import '../models.dart';
import 'indicators.dart';
import 'smc.dart' show pivotHighs, pivotLows;

/// إشارة AN0 بعد اكتمال إعادة اختبار FVG وإغلاق شمعة التأكيد.
/// مستويات الإبطال والهدف حسابات توضيحية وليست ضماناً أو أوامر تداول.
class AN0Signal {
  final int index;
  final int direction; // +1 شراء، -1 بيع
  final int sweepIndex;
  final int bosIndex;
  final double entry;
  final double invalidation;
  final double target;
  final double fvgTop;
  final double fvgBottom;

  const AN0Signal({
    required this.index,
    required this.direction,
    required this.sweepIndex,
    required this.bosIndex,
    required this.entry,
    required this.invalidation,
    required this.target,
    required this.fvgTop,
    required this.fvgBottom,
  });
}

class AN0Result {
  final List<AN0Signal> signals;
  const AN0Result(this.signals);

  AN0Signal? get latest => signals.isEmpty ? null : signals.last;
}

class _Level {
  final int index;
  final double price;
  const _Level(this.index, this.price);
}

class _Sweep {
  final int index;
  final double extreme;
  const _Sweep(this.index, this.extreme);
}

class _Setup {
  final int direction;
  final int bosIndex;
  final _Sweep sweep;
  final double top;
  final double bottom;
  const _Setup(this.direction, this.bosIndex, this.sweep, this.top, this.bottom);
}

/// AN0 = Trend + Liquidity Sweep + BOS + FVG Retest.
/// لا يستخدم الشمعة الأخيرة لأنها قد تكون حية، ولا يغيّر بيانات الإدخال.
AN0Result buildAN0(
  List<Candle> candles, {
  int fastPeriod = 21,
  int slowPeriod = 55,
  int atrPeriod = 14,
  int adxPeriod = 14,
  int swingLeft = 3,
  int swingRight = 3,
  int maxSweepAge = 12,
  int setupExpiry = 12,
  int cooldownBars = 12,
  double minAdx = 18,
  double minGapAtr = 0.12,
  double stopBufferAtr = 0.12,
  double maxRiskAtr = 3.5,
  double rewardRisk = 1.5,
}) {
  final n = candles.length;
  final minHistory = slowPeriod + 2 * adxPeriod + swingLeft + swingRight + 2;
  if (n < minHistory) return const AN0Result(<AN0Signal>[]);

  final closes = candles.map((c) => c.close).toList();
  final fast = ema(closes, fastPeriod);
  final slow = ema(closes, slowPeriod);
  final volatility = atr(candles, atrPeriod);
  final adx = adxCalc(candles, adxPeriod);
  final highPivots = {
    for (final p in pivotHighs(candles, swingLeft, swingRight))
      p.i + swingRight: p,
  };
  final lowPivots = {
    for (final p in pivotLows(candles, swingLeft, swingRight))
      p.i + swingRight: p,
  };

  final signals = <AN0Signal>[];
  _Level? swingHigh, swingLow;
  _Sweep? lowSweep, highSweep;
  _Setup? pending;
  var lastSignalIndex = -cooldownBars - 1;
  var lastSignalDirection = 0;
  final completedEnd = n - 2;

  bool trendAllows(int i, int direction) {
    if (i < 5 ||
        !fast[i].isFinite ||
        !slow[i].isFinite ||
        !slow[i - 5].isFinite ||
        !adx.adx[i].isFinite ||
        !adx.plus[i].isFinite ||
        !adx.minus[i].isFinite ||
        adx.adx[i] < minAdx) {
      return false;
    }
    if (direction > 0) {
      return fast[i] > slow[i] &&
          slow[i] > slow[i - 5] &&
          candles[i].close > fast[i] &&
          adx.plus[i] > adx.minus[i];
    }
    return fast[i] < slow[i] &&
        slow[i] < slow[i - 5] &&
        candles[i].close < fast[i] &&
        adx.minus[i] > adx.plus[i];
  }

  bool strongBody(int i, int direction, {double minBodyRatio = 0.35}) {
    final candle = candles[i];
    final range = candle.high - candle.low;
    if (range <= 0) return false;
    final body = candle.close - candle.open;
    return (direction > 0 ? body > 0 : body < 0) &&
        body.abs() / range >= minBodyRatio;
  }

  for (var i = 1; i <= completedEnd; i++) {
    final highPivot = highPivots[i];
    if (highPivot != null) swingHigh = _Level(highPivot.i, highPivot.p);
    final lowPivot = lowPivots[i];
    if (lowPivot != null) swingLow = _Level(lowPivot.i, lowPivot.p);

    final atrNow = volatility[i];
    if (!atrNow.isFinite || atrNow <= 0) continue;

    if (lowSweep != null && i - lowSweep.index > maxSweepAge) lowSweep = null;
    if (highSweep != null && i - highSweep.index > maxSweepAge) highSweep = null;

    final setup = pending;
    if (setup != null) {
      final expired = i - setup.bosIndex > setupExpiry;
      final invalidated = setup.direction > 0
          ? candles[i].close < setup.bottom
          : candles[i].close > setup.top;
      if (expired || invalidated) {
        pending = null;
      } else {
        final candle = candles[i];
        final touched = candle.low <= setup.top && candle.high >= setup.bottom;
        if (touched) {
          final mid = (setup.top + setup.bottom) / 2;
          final confirmsRetest = setup.direction > 0
              ? candle.close >= mid && strongBody(i, 1)
              : candle.close <= mid && strongBody(i, -1);
          final cooldownOk = i - lastSignalIndex > cooldownBars;
          final directionChanged = lastSignalDirection != setup.direction;

          if (confirmsRetest &&
              trendAllows(i, setup.direction) &&
              cooldownOk &&
              directionChanged) {
            final stop = setup.direction > 0
                ? setup.sweep.extreme - atrNow * stopBufferAtr
                : setup.sweep.extreme + atrNow * stopBufferAtr;
            final risk = setup.direction > 0
                ? candle.close - stop
                : stop - candle.close;
            if (risk > 0 && risk <= atrNow * maxRiskAtr && risk.isFinite) {
              signals.add(
                AN0Signal(
                  index: i,
                  direction: setup.direction,
                  sweepIndex: setup.sweep.index,
                  bosIndex: setup.bosIndex,
                  entry: candle.close,
                  invalidation: stop,
                  target: candle.close + setup.direction * risk * rewardRisk,
                  fvgTop: setup.top,
                  fvgBottom: setup.bottom,
                ),
              );
              lastSignalIndex = i;
              lastSignalDirection = setup.direction;
            }
          }
          // لا نكرر الإشارة على لمسات متتالية للمنطقة نفسها.
          pending = null;
          continue;
        }
      }
    }

    final low = candles[i].low;
    final high = candles[i].high;
    final close = candles[i].close;
    final open = candles[i].open;
    final sweepBuffer = atrNow * 0.03;

    final support = swingLow;
    if (support != null &&
        i - support.index <= 40 &&
        low < support.price - sweepBuffer &&
        close > support.price) {
      lowSweep = _Sweep(i, low);
      swingLow = null;
    }

    final resistance = swingHigh;
    if (resistance != null &&
        i - resistance.index <= 40 &&
        high > resistance.price + sweepBuffer &&
        close < resistance.price) {
      highSweep = _Sweep(i, high);
      swingHigh = null;
    }

    if (i < 2 || pending != null) continue;
    final priorClose = candles[i - 1].close;
    final minGap = atrNow * minGapAtr;

    final buySweep = lowSweep;
    final highLevel = swingHigh;
    final bullishGap = low - candles[i - 2].high;
    final bullishBos = buySweep != null &&
        i > buySweep.index &&
        i - buySweep.index <= maxSweepAge &&
        highLevel != null &&
        priorClose <= highLevel.price &&
        close > highLevel.price &&
        close > open &&
        strongBody(i, 1, minBodyRatio: 0.45) &&
        trendAllows(i, 1) &&
        bullishGap >= minGap;
    if (bullishBos) {
      pending = _Setup(
        1,
        i,
        buySweep,
        low,
        candles[i - 2].high,
      );
      lowSweep = null;
      swingHigh = null;
      continue;
    }

    final sellSweep = highSweep;
    final lowLevel = swingLow;
    final bearishGap = candles[i - 2].low - high;
    final bearishBos = sellSweep != null &&
        i > sellSweep.index &&
        i - sellSweep.index <= maxSweepAge &&
        lowLevel != null &&
        priorClose >= lowLevel.price &&
        close < lowLevel.price &&
        close < open &&
        strongBody(i, -1, minBodyRatio: 0.45) &&
        trendAllows(i, -1) &&
        bearishGap >= minGap;
    if (bearishBos) {
      pending = _Setup(
        -1,
        i,
        sellSweep,
        candles[i - 2].low,
        high,
      );
      highSweep = null;
      swingLow = null;
    }
  }

  return AN0Result(List<AN0Signal>.unmodifiable(signals));
}
