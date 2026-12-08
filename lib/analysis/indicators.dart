import 'dart:math' as math;
import '../models.dart';

List<double> _nans(int n) => List<double>.filled(n, double.nan);

List<double> sma(List<double> v, int p) {
  final out = _nans(v.length);
  for (var i = p - 1; i < v.length; i++) {
    double s = 0;
    var ok = true;
    for (var j = i - p + 1; j <= i; j++) {
      if (v[j].isNaN) {
        ok = false;
        break;
      }
      s += v[j];
    }
    if (ok) out[i] = s / p;
  }
  return out;
}

List<double> ema(List<double> v, int p) {
  final out = _nans(v.length);
  if (v.length < p) return out;
  double s = 0;
  for (var i = 0; i < p; i++) {
    s += v[i];
  }
  var e = s / p;
  out[p - 1] = e;
  final k = 2 / (p + 1);
  for (var i = p; i < v.length; i++) {
    e = v[i] * k + e * (1 - k);
    out[i] = e;
  }
  return out;
}

List<double> rsi(List<double> v, [int p = 14]) {
  final out = _nans(v.length);
  if (p < 1 || v.length <= p) return out;
  double g = 0, l = 0;
  for (var i = 1; i <= p; i++) {
    final d = v[i] - v[i - 1];
    if (d >= 0) {
      g += d;
    } else {
      l -= d;
    }
  }
  var ag = g / p, al = l / p;
  double value() => al == 0 ? (ag == 0 ? 50 : 100) : 100 - 100 / (1 + ag / al);
  out[p] = value();
  for (var i = p + 1; i < v.length; i++) {
    final d = v[i] - v[i - 1];
    ag = (ag * (p - 1) + (d > 0 ? d : 0)) / p;
    al = (al * (p - 1) + (d < 0 ? -d : 0)) / p;
    out[i] = value();
  }
  return out;
}

class Macd {
  final List<double> line, signal, hist;
  Macd(this.line, this.signal, this.hist);
}

Macd macd(List<double> v, [int f = 12, int s = 26, int sig = 9]) {
  final n = v.length;
  final ef = ema(v, f), es = ema(v, s);
  final line = _nans(n), signal = _nans(n), hist = _nans(n);
  for (var i = 0; i < n; i++) {
    if (!ef[i].isNaN && !es[i].isNaN) line[i] = ef[i] - es[i];
  }
  final first = s - 1;
  if (n > first + sig) {
    final valid = line.sublist(first);
    final sv = ema(valid, sig);
    for (var i = 0; i < sv.length; i++) {
      signal[first + i] = sv[i];
      if (!sv[i].isNaN) hist[first + i] = line[first + i] - sv[i];
    }
  }
  return Macd(line, signal, hist);
}

class FilteredMacd {
  final Macd values;
  final List<int> signals; // +1 شراء، -1 بيع، 0 بلا إشارة
  const FilteredMacd(this.values, this.signals);
}

/// MACD أسرع تجريبي، مع مرشحات لتقليل تقاطعات الضوضاء وتكرارها.
/// لا يثبت ذلك ربحية الاستراتيجية؛ الإشارة حدث عند التقاطع لا حالة مستمرة.
FilteredMacd macdFastFiltered(
  List<Candle> candles, {
  int fastPeriod = 8,
  int slowPeriod = 21,
  int signalPeriod = 5,
  int trendPeriod = 50,
  int atrPeriod = 14,
  double minHistogramAtr = 0.05,
  int cooldownBars = 5,
}) {
  final closes = candles.map((c) => c.close).toList();
  final values = macd(closes, fastPeriod, slowPeriod, signalPeriod);
  final trend = ema(closes, trendPeriod);
  final volatility = atr(candles, atrPeriod);
  final signals = List<int>.filled(candles.length, 0);
  var lastSignal = -cooldownBars - 1;

  for (var i = 1; i < candles.length; i++) {
    final line = values.line[i], signal = values.signal[i];
    final prevLine = values.line[i - 1], prevSignal = values.signal[i - 1];
    final hist = values.hist[i], prevHist = values.hist[i - 1];
    final emaTrend = trend[i], atrNow = volatility[i];
    if ([
      line,
      signal,
      prevLine,
      prevSignal,
      hist,
      prevHist,
      emaTrend,
      atrNow,
    ].any((x) => !x.isFinite)) {
      continue;
    }

    final threshold = atrNow * minHistogramAtr;
    if (threshold <= 0 || i - lastSignal <= cooldownBars) continue;

    final crossUp = prevLine <= prevSignal && line > signal;
    final crossDown = prevLine >= prevSignal && line < signal;
    final candle = candles[i];
    final longOk =
        crossUp &&
        line > 0 &&
        hist >= threshold &&
        hist > prevHist &&
        candle.close > emaTrend &&
        candle.close > candle.open;
    final shortOk =
        crossDown &&
        line < 0 &&
        hist <= -threshold &&
        hist < prevHist &&
        candle.close < emaTrend &&
        candle.close < candle.open;

    if (longOk) {
      signals[i] = 1;
      lastSignal = i;
    } else if (shortOk) {
      signals[i] = -1;
      lastSignal = i;
    }
  }
  return FilteredMacd(values, signals);
}

class Bands {
  final List<double> upper, mid, lower;
  Bands(this.upper, this.mid, this.lower);
}

Bands bollinger(List<double> v, [int p = 20, double k = 2]) {
  final n = v.length;
  final mid = sma(v, p);
  final up = _nans(n), lo = _nans(n);
  for (var i = p - 1; i < n; i++) {
    if (mid[i].isNaN) continue;
    double sq = 0;
    for (var j = i - p + 1; j <= i; j++) {
      sq += math.pow(v[j] - mid[i], 2).toDouble();
    }
    final sd = math.sqrt(sq / p);
    up[i] = mid[i] + k * sd;
    lo[i] = mid[i] - k * sd;
  }
  return Bands(up, mid, lo);
}

List<double> atr(List<Candle> c, [int p = 14]) {
  final n = c.length;
  final out = _nans(n);
  if (n <= p) return out;
  final tr = List<double>.filled(n, 0);
  for (var i = 1; i < n; i++) {
    tr[i] = math.max(
        c[i].high - c[i].low,
        math.max((c[i].high - c[i - 1].close).abs(),
            (c[i].low - c[i - 1].close).abs()));
  }
  double s = 0;
  for (var i = 1; i <= p; i++) {
    s += tr[i];
  }
  var a = s / p;
  out[p] = a;
  for (var i = p + 1; i < n; i++) {
    a = (a * (p - 1) + tr[i]) / p;
    out[i] = a;
  }
  return out;
}

class Stoch {
  final List<double> k, d;
  Stoch(this.k, this.d);
}

Stoch stoch(List<Candle> c, [int p = 14, int ks = 3, int ds = 3]) {
  final n = c.length;
  final raw = _nans(n);
  for (var i = p - 1; i < n; i++) {
    double hh = -double.infinity, ll = double.infinity;
    for (var j = i - p + 1; j <= i; j++) {
      hh = math.max(hh, c[j].high);
      ll = math.min(ll, c[j].low);
    }
    raw[i] = hh == ll ? 50 : (c[i].close - ll) / (hh - ll) * 100;
  }
  final k = sma(raw, ks);
  return Stoch(k, sma(k, ds));
}

class AdxResult {
  final List<double> adx, plus, minus;
  AdxResult(this.adx, this.plus, this.minus);
}

AdxResult adxCalc(List<Candle> c, [int p = 14]) {
  final n = c.length;
  final adxV = _nans(n), pdi = _nans(n), mdi = _nans(n);
  if (n < 2 * p + 1) return AdxResult(adxV, pdi, mdi);
  final tr = List<double>.filled(n, 0);
  final pdm = List<double>.filled(n, 0);
  final mdm = List<double>.filled(n, 0);
  for (var i = 1; i < n; i++) {
    final up = c[i].high - c[i - 1].high;
    final dn = c[i - 1].low - c[i].low;
    pdm[i] = (up > dn && up > 0) ? up : 0;
    mdm[i] = (dn > up && dn > 0) ? dn : 0;
    tr[i] = math.max(
        c[i].high - c[i].low,
        math.max((c[i].high - c[i - 1].close).abs(),
            (c[i].low - c[i - 1].close).abs()));
  }
  double str = 0, sp = 0, sm = 0;
  for (var i = 1; i <= p; i++) {
    str += tr[i];
    sp += pdm[i];
    sm += mdm[i];
  }
  final dx = _nans(n);
  void calc(int i) {
    pdi[i] = str == 0 ? 0 : 100 * sp / str;
    mdi[i] = str == 0 ? 0 : 100 * sm / str;
    final s = pdi[i] + mdi[i];
    dx[i] = s == 0 ? 0 : 100 * (pdi[i] - mdi[i]).abs() / s;
  }

  calc(p);
  for (var i = p + 1; i < n; i++) {
    str = str - str / p + tr[i];
    sp = sp - sp / p + pdm[i];
    sm = sm - sm / p + mdm[i];
    calc(i);
  }
  double a = 0;
  for (var i = p; i < 2 * p; i++) {
    a += dx[i];
  }
  a /= p;
  adxV[2 * p - 1] = a;
  for (var i = 2 * p; i < n; i++) {
    a = (a * (p - 1) + dx[i]) / p;
    adxV[i] = a;
  }
  return AdxResult(adxV, pdi, mdi);
}

List<double> cci(List<Candle> c, [int p = 20]) {
  final n = c.length;
  final out = _nans(n);
  final tp = c.map((e) => (e.high + e.low + e.close) / 3).toList();
  final m = sma(tp, p);
  for (var i = p - 1; i < n; i++) {
    double md = 0;
    for (var j = i - p + 1; j <= i; j++) {
      md += (tp[j] - m[i]).abs();
    }
    md /= p;
    out[i] = md == 0 ? 0 : (tp[i] - m[i]) / (0.015 * md);
  }
  return out;
}

List<double> williamsR(List<Candle> c, [int p = 14]) {
  final n = c.length;
  final out = _nans(n);
  for (var i = p - 1; i < n; i++) {
    double hh = -double.infinity, ll = double.infinity;
    for (var j = i - p + 1; j <= i; j++) {
      hh = math.max(hh, c[j].high);
      ll = math.min(ll, c[j].low);
    }
    out[i] = hh == ll ? -50 : (hh - c[i].close) / (hh - ll) * -100;
  }
  return out;
}


/// HH (Hybrid Harmony): خط واحد يجمع Zero-Lag v4 وVolatility v2 وPredictive v2.
/// القيم محسوبة على الشموع الحالية؛ يستحسن تمرير الشموع المغلقة للرسم والإشارة.
List<double> hhSeries(List<Candle> c, {int p = 20, int fast = 2, int slow = 30}) {
  final n = c.length;
  final close = c.map((e) => e.close).toList();
  final out = _nans(n);
  if (n == 0) return out;

  final atrV = atr(c, 14);
  final er = _hhEr(close, p);
  final kama = _hhKama(close, er, fast, slow);
  final zeroLag = _nans(n);
  final volatility = _nans(n);
  final predictive = _nans(n);
  final velocity = _nans(n);
  final base = ema(close, p);
  final smoothEr = ema(er, 3);
  final atrMean = sma(atrV, 30);
  final alphaRaw = _nans(n);

  for (var i = 0; i < n; i++) {
    final e = smoothEr[i].isFinite ? smoothEr[i] : er[i];
    final a = atrV[i];
    if (kama[i].isFinite && a.isFinite && i >= (p - 1) ~/ 2) {
      final correction = (0.35 * (close[i] - close[i - (p - 1) ~/ 2]) * e)
          .clamp(-0.60 * a, 0.60 * a)
          .toDouble();
      zeroLag[i] = kama[i] + correction;
    } else {
      zeroLag[i] = kama[i];
    }

    final ratio = a.isFinite && atrMean[i].isFinite && atrMean[i] != 0
        ? (a / atrMean[i]).clamp(0, 2).toDouble() / 2
        : 1.0;
    final factor = (0.85 * e + 0.15 * ratio).clamp(0, 1).toDouble();
    alphaRaw[i] = 2 / (slow + 1) +
        factor * (2 / (fast + 1) - 2 / (slow + 1));
    if (i >= 5 && base[i].isFinite && base[i - 5].isFinite) {
      velocity[i] = (base[i] - base[i - 5]) / 5;
    }
  }

  final alpha = ema(alphaRaw, 3);
  final smoothVelocity = ema(velocity, 5);
  for (var i = 0; i < n; i++) {
    if (i == 0) {
      volatility[i] = close[i];
    } else {
      final a = alpha[i].isFinite ? alpha[i] : 2 / (slow + 1);
      volatility[i] = a * close[i] + (1 - a) * volatility[i - 1];
    }
    if (base[i].isFinite && atrV[i].isFinite) {
      final sv = smoothVelocity[i];
      final e = smoothEr[i].isFinite ? smoothEr[i] : er[i];
      final pred = (2 * (sv.isFinite ? sv : 0) * e)
          .clamp(-0.70 * atrV[i], 0.70 * atrV[i])
          .toDouble();
      predictive[i] = base[i] + 0.65 * pred;
    }

    final values = [zeroLag[i], volatility[i], predictive[i]]
        .where((v) => v.isFinite)
        .toList()
      ..sort();
    if (values.length == 3) out[i] = values[1];
  }
  return out;
}

List<double> _hhEr(List<double> close, int p) {
  final out = List<double>.filled(close.length, 0.0);
  for (var i = p; i < close.length; i++) {
    var volatility = 0.0;
    for (var j = i - p + 1; j <= i; j++) {
      volatility += (close[j] - close[j - 1]).abs();
    }
    out[i] = volatility == 0
        ? 0
        : ((close[i] - close[i - p]).abs() / volatility).clamp(0, 1).toDouble();
  }
  return out;
}

List<double> _hhKama(List<double> close, List<double> er, int fast, int slow) {
  final out = List<double>.filled(close.length, double.nan);
  if (close.isEmpty) return out;
  out[0] = close[0];
  final fa = 2 / (fast + 1), sa = 2 / (slow + 1);
  for (var i = 1; i < close.length; i++) {
    final sc = (er[i] * (fa - sa) + sa);
    out[i] = out[i - 1] + sc * sc * (close[i] - out[i - 1]);
  }
  return out;
}
