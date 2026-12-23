#!/usr/bin/env python3
"""Multi-equation experimental lab for designing a new indicator.

Tests 8 distinct, causal mathematical equation families across 4 Binance 4h
datasets (BTC, ETH, SOL, BNB) with strict In-Sample (60%) / Out-of-Sample (40%)
splits, next-bar-open execution, and 10 bps round-trip fees.
"""
import csv
import json
import math
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Callable, List, Tuple

ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = ROOT / 'docs' / 'research' / 'aor_backtest' / 'data'
OUT_DIR = Path(__file__).resolve().parent
RESULTS_DIR = OUT_DIR / 'results'
SYMBOLS = ['BTCUSDT', 'ETHUSDT', 'SOLUSDT', 'BNBUSDT']
COST_RT = 0.001  # 10 bps round-trip


@dataclass
class Bar:
    t: datetime
    o: float
    h: float
    l: float
    c: float
    v: float


def load_bars(symbol: str) -> List[Bar]:
    path = DATA_DIR / f'{symbol}_4h.csv'
    with path.open() as f:
        return [
            Bar(
                t=datetime.fromisoformat(r['open_time_utc']),
                o=float(r['open']),
                h=float(r['high']),
                l=float(r['low']),
                c=float(r['close']),
                v=float(r['volume']),
            )
            for r in csv.DictReader(f)
        ]


# ---------------------------------------------------------------------------
# Common causal math primitives
# ---------------------------------------------------------------------------

def atr_series(bars: List[Bar], period: int = 14) -> List[float]:
    n = len(bars)
    out = [math.nan] * n
    tr = [0.0] * n
    for i in range(1, n):
        tr[i] = max(
            bars[i].h - bars[i].l,
            abs(bars[i].h - bars[i - 1].c),
            abs(bars[i].l - bars[i - 1].c),
        )
    if n <= period:
        return out
    a = sum(tr[1 : period + 1]) / period
    out[period] = a
    for i in range(period + 1, n):
        a = (a * (period - 1) + tr[i]) / period
        out[i] = a
    return out


def ema_series(vals: List[float], period: int) -> List[float]:
    n = len(vals)
    out = [math.nan] * n
    k = 2.0 / (period + 1.0)
    prev = math.nan
    buf = []
    for i, x in enumerate(vals):
        if not math.isfinite(x):
            continue
        if not math.isfinite(prev):
            buf.append(x)
            if len(buf) == period:
                prev = sum(buf) / period
                out[i] = prev
        else:
            prev = x * k + prev * (1.0 - k)
            out[i] = prev
    return out


def wma_series(vals: List[float], period: int) -> List[float]:
    n = len(vals)
    out = [math.nan] * n
    denom = period * (period + 1) / 2.0
    for i in range(period - 1, n):
        window = vals[i - period + 1 : i + 1]
        if any(not math.isfinite(x) for x in window):
            continue
        out[i] = sum((idx + 1) * x for idx, x in enumerate(window)) / denom
    return out


def hma_series(vals: List[float], period: int) -> List[float]:
    half = max(2, period // 2)
    sqrt_p = max(2, int(round(math.sqrt(period))))
    w1 = wma_series(vals, half)
    w2 = wma_series(vals, period)
    diff = [
        (2.0 * a - b) if (math.isfinite(a) and math.isfinite(b)) else math.nan
        for a, b in zip(w1, w2)
    ]
    return wma_series(diff, sqrt_p)


# ---------------------------------------------------------------------------
# 8 Candidate Equation Families (all return list of signals: +1, -1, 0)
# ---------------------------------------------------------------------------

def eq1_kalman_innovation(bars: List[Bar]) -> List[int]:
    """EQ1: Adaptive Kalman Filter + Innovation Z-Score & Velocity."""
    n = len(bars)
    sig = [0] * n
    av = atr_series(bars, 14)
    vol_ema = ema_series([b.v for b in bars], 20)
    if n < 50:
        return sig

    x = bars[20].c
    v = 0.0
    p00, p01, p11 = 1.0, 0.0, 1.0
    state = 0

    for i in range(21, n):
        a = av[i] if math.isfinite(av[i]) and av[i] > 0 else max(bars[i].h - bars[i].l, 1e-8)
        vr = (bars[i].v / vol_ema[i]) if (math.isfinite(vol_ema[i]) and vol_ema[i] > 0) else 1.0
        vr = max(0.3, min(3.0, vr))

        # Predict
        x_pred = x + v
        v_pred = 0.85 * v
        q_x = (0.15 * a) ** 2
        q_v = (0.05 * a) ** 2
        p00_p = p00 + 2 * p01 + p11 + q_x
        p01_p = 0.85 * (p01 + p11)
        p11_p = 0.7225 * p11 + q_v

        # Measurement noise scales inversely with relative volume
        r_meas = ((0.65 * a) ** 2) / vr
        innov = bars[i].c - x_pred
        s = p00_p + r_meas
        k0 = p00_p / s
        k1 = p01_p / s

        x = x_pred + k0 * innov
        v = v_pred + k1 * innov
        p00 = (1.0 - k0) * p00_p
        p01 = (1.0 - k0) * p01_p
        p11 = p11_p - k1 * p01_p

        z_innov = innov / math.sqrt(s) if s > 0 else 0.0
        v_norm = v / a if a > 0 else 0.0

        if i < 40:
            continue
        if state <= 0 and z_innov > 0.55 and v_norm > 0.06:
            state = 1
            sig[i] = 1
        elif state >= 0 and z_innov < -0.55 and v_norm < -0.06:
            state = -1
            sig[i] = -1
    return sig


def eq2_kinetic_squeeze(bars: List[Bar]) -> List[int]:
    """EQ2: Volume-Weighted Kinetic Energy + Volatility Compression Release."""
    n = len(bars)
    sig = [0] * n
    atr5 = atr_series(bars, 5)
    atr34 = atr_series(bars, 34)
    atr14 = atr_series(bars, 14)
    vol_ema = ema_series([b.v for b in bars], 20)

    ke_raw = [0.0] * n
    for i in range(1, n):
        a = atr14[i] if math.isfinite(atr14[i]) and atr14[i] > 0 else 0.0
        vr = (bars[i].v / vol_ema[i]) if (math.isfinite(vol_ema[i]) and vol_ema[i] > 0) else 1.0
        vr = max(0.2, min(4.0, vr))
        if a > 0:
            vel = (bars[i].c - bars[i - 1].c) / a
            ke_raw[i] = 0.5 * vr * (vel * abs(vel))
    ke_smooth = ema_series(ke_raw, 5)

    in_squeeze = False
    cooldown = 0
    for i in range(40, n):
        if not (math.isfinite(atr5[i]) and math.isfinite(atr34[i]) and atr34[i] > 0 and math.isfinite(ke_smooth[i])):
            continue
        comp = atr5[i] / atr34[i]
        if comp < 0.78:
            in_squeeze = True
        if cooldown > 0:
            cooldown -= 1
            continue
        if in_squeeze and comp > 0.88:
            if ke_smooth[i] > 0.35:
                sig[i] = 1
                in_squeeze = False
                cooldown = 6
            elif ke_smooth[i] < -0.35:
                sig[i] = -1
                in_squeeze = False
                cooldown = 6
    return sig


def eq3_supersmoother_laguerre(bars: List[Bar]) -> List[int]:
    """EQ3: Ehlers 2-Pole SuperSmoother + Adaptive Laguerre RSI."""
    n = len(bars)
    sig = [0] * n
    if n < 60:
        return sig

    # 2-pole SuperSmoother (period = 24)
    period = 24.0
    a1 = math.exp(-1.414 * math.pi / period)
    b1 = 2.0 * a1 * math.cos(1.414 * math.pi / period)
    c2 = b1
    c3 = -(a1 * a1)
    c1 = 1.0 - c2 - c3
    ss = [bars[i].c for i in range(n)]
    for i in range(2, n):
        ss[i] = c1 * 0.5 * (bars[i].c + bars[i - 1].c) + c2 * ss[i - 1] + c3 * ss[i - 2]

    av = atr_series(bars, 14)
    l0 = l1 = l2 = l3 = bars[20].c
    prev_lrsi = 0.5
    state = 0

    for i in range(21, n):
        # Kaufman ER for adaptive gamma
        net = abs(bars[i].c - bars[i - 10].c)
        tot = sum(abs(bars[k].c - bars[k - 1].c) for k in range(i - 9, i + 1))
        er = (net / tot) if tot > 0 else 0.5
        gamma = 0.80 - 0.50 * er  # fast in trend, smooth in chop

        p_l0, p_l1, p_l2, p_l3 = l0, l1, l2, l3
        l0 = (1.0 - gamma) * bars[i].c + gamma * p_l0
        l1 = -gamma * l0 + p_l0 + gamma * p_l1
        l2 = -gamma * l1 + p_l1 + gamma * p_l2
        l3 = -gamma * l2 + p_l2 + gamma * p_l3

        cu = 0.0
        cd = 0.0
        if l0 >= l1: cu += l0 - l1
        else: cd += l1 - l0
        if l1 >= l2: cu += l1 - l2
        else: cd += l2 - l1
        if l2 >= l3: cu += l2 - l3
        else: cd += l3 - l2
        lrsi = cu / (cu + cd) if (cu + cd) > 0 else 0.5

        a = av[i] if math.isfinite(av[i]) and av[i] > 0 else 0.0
        if i >= 45 and a > 0:
            if state <= 0 and bars[i].c > ss[i] + 0.15 * a and prev_lrsi <= 0.30 and lrsi > 0.30:
                state = 1
                sig[i] = 1
            elif state >= 0 and bars[i].c < ss[i] - 0.15 * a and prev_lrsi >= 0.70 and lrsi < 0.70:
                state = -1
                sig[i] = -1
        prev_lrsi = lrsi
    return sig


def eq4_asymmetric_absorption(bars: List[Bar]) -> List[int]:
    """EQ4: Asymmetric Wick-Absorption & Volume-Weighted CLV Pressure."""
    n = len(bars)
    sig = [0] * n
    vol_ema = ema_series([b.v for b in bars], 20)
    av = atr_series(bars, 14)

    press = [0.0] * n
    for i in range(n):
        rng = bars[i].h - bars[i].l
        if rng <= 0:
            continue
        vr = (bars[i].v / vol_ema[i]) if (math.isfinite(vol_ema[i]) and vol_ema[i] > 0) else 1.0
        vr = max(0.25, min(3.5, vr))
        lower_wick = min(bars[i].o, bars[i].c) - bars[i].l
        upper_wick = bars[i].h - max(bars[i].o, bars[i].c)
        clv = ((bars[i].c - bars[i].l) - (bars[i].h - bars[i].c)) / rng
        absorb = (lower_wick - upper_wick) / rng
        press[i] = vr * (0.60 * absorb + 0.40 * clv)

    p_fast = ema_series(press, 5)
    p_slow = ema_series(press, 21)
    ema50 = ema_series([b.c for b in bars], 50)

    state = 0
    for i in range(55, n):
        if not (math.isfinite(p_fast[i]) and math.isfinite(p_slow[i]) and math.isfinite(ema50[i]) and math.isfinite(av[i])):
            continue
        diff = p_fast[i] - p_slow[i]
        prev_diff = p_fast[i - 1] - p_slow[i - 1]
        if state <= 0 and prev_diff <= 0.12 and diff > 0.12 and bars[i].c > ema50[i] - 0.5 * av[i]:
            state = 1
            sig[i] = 1
        elif state >= 0 and prev_diff >= -0.12 and diff < -0.12 and bars[i].c < ema50[i] + 0.5 * av[i]:
            state = -1
            sig[i] = -1
    return sig


def eq5_ou_regime(bars: List[Bar]) -> List[int]:
    """EQ5: Ornstein-Uhlenbeck Mean-Reversion Speed vs Drift Regime."""
    n = len(bars)
    sig = [0] * n
    w = 30
    cooldown = 0

    for i in range(w + 5, n):
        if cooldown > 0:
            cooldown -= 1
            continue
        # OLS on log-prices: dp_t = a + b * p_{t-1}
        xs = [math.log(bars[k - 1].c) for k in range(i - w + 1, i + 1)]
        ys = [math.log(bars[k].c) - math.log(bars[k - 1].c) for k in range(i - w + 1, i + 1)]
        mx = sum(xs) / w
        my = sum(ys) / w
        sxx = sum((x - mx) ** 2 for x in xs)
        if sxx <= 1e-12:
            continue
        sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
        b = sxy / sxx
        a = my - b * mx
        theta = -b  # positive theta => mean reverting

        res = [y - (a + b * x) for x, y in zip(xs, ys)]
        sigma = math.sqrt(sum(r * r for r in res) / max(1, w - 2))
        if sigma <= 1e-9:
            continue

        cur_x = math.log(bars[i].c)
        if theta > 0.08:
            # Mean-reversion regime
            mu = a / theta
            std_eq = sigma / math.sqrt(2.0 * theta)
            z = (cur_x - mu) / std_eq if std_eq > 1e-9 else 0.0
            if z < -2.0:
                sig[i] = 1
                cooldown = 5
            elif z > 2.0:
                sig[i] = -1
                cooldown = 5
        elif theta < 0.015:
            # Drift / trend regime
            drift_z = my / (sigma / math.sqrt(w))
            if drift_z > 1.8:
                sig[i] = 1
                cooldown = 8
            elif drift_z < -1.8:
                sig[i] = -1
                cooldown = 8
    return sig


def eq6_parkinson_curvature(bars: List[Bar]) -> List[int]:
    """EQ6: Parkinson-Normalized Log-Price Velocity & Acceleration (Curvature)."""
    n = len(bars)
    sig = [0] * n
    log_c = [math.log(max(b.c, 1e-8)) for b in bars]
    hl2 = [(math.log(max(b.h, 1e-8) / max(b.l, 1e-8))) ** 2 for b in bars]
    park_var = ema_series(hl2, 20)
    smooth1 = ema_series(log_c, 8)
    smooth2 = ema_series(smooth1, 8)

    vel = [math.nan] * n
    acc = [math.nan] * n
    for i in range(25, n):
        if not (math.isfinite(smooth2[i]) and math.isfinite(smooth2[i - 1]) and math.isfinite(park_var[i])):
            continue
        vol_p = math.sqrt(max(park_var[i] / (4.0 * math.log(2.0)), 1e-10))
        vel[i] = (smooth2[i] - smooth2[i - 1]) / vol_p
        if math.isfinite(vel[i - 1]):
            acc[i] = vel[i] - vel[i - 1]

    state = 0
    for i in range(30, n):
        if not (math.isfinite(vel[i]) and math.isfinite(acc[i]) and math.isfinite(acc[i - 1])):
            continue
        if state <= 0 and vel[i] > 0.12 and acc[i - 1] <= 0.04 and acc[i] > 0.04:
            state = 1
            sig[i] = 1
        elif state >= 0 and vel[i] < -0.12 and acc[i - 1] >= -0.04 and acc[i] < -0.04:
            state = -1
            sig[i] = -1
    return sig


def eq7_entropy_hull(bars: List[Bar]) -> List[int]:
    """EQ7: Directional Shannon Entropy-Gated Hull Moving Average Envelope."""
    n = len(bars)
    sig = [0] * n
    closes = [b.c for b in bars]
    hma = hma_series(closes, 21)
    av = atr_series(bars, 14)

    w = 20
    state = 0
    for i in range(45, n):
        if not (math.isfinite(hma[i]) and math.isfinite(hma[i - 1]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        # 3-state directional entropy: strong down, neutral, strong up
        counts = [0, 0, 0]
        for k in range(i - w + 1, i + 1):
            r = (bars[k].c - bars[k - 1].c) / av[k] if (math.isfinite(av[k]) and av[k] > 0) else 0.0
            if r > 0.25:
                counts[2] += 1
            elif r < -0.25:
                counts[0] += 1
            else:
                counts[1] += 1
        ent = 0.0
        for c in counts:
            if c > 0:
                p = c / w
                ent -= p * math.log(p)
        ent_norm = ent / math.log(3.0)  # 0..1

        # Ordered regime => lower entropy
        if ent_norm < 0.88:
            if state <= 0 and bars[i].c > hma[i] + 0.25 * av[i] and hma[i] > hma[i - 1]:
                state = 1
                sig[i] = 1
            elif state >= 0 and bars[i].c < hma[i] - 0.25 * av[i] and hma[i] < hma[i - 1]:
                state = -1
                sig[i] = -1
    return sig


def eq8_fisher_fractal(bars: List[Bar]) -> List[int]:
    """EQ8: Fisher-Transformed Fractal Efficiency Flow."""
    n = len(bars)
    sig = [0] * n
    av = atr_series(bars, 14)
    vol_ema = ema_series([b.v for b in bars], 20)
    ema100 = ema_series([b.c for b in bars], 100)

    raw = [0.0] * n
    for i in range(15, n):
        net = bars[i].c - bars[i - 14].c
        tot = sum(abs(bars[k].c - bars[k - 1].c) for k in range(i - 13, i + 1))
        er_signed = (net / tot) if tot > 0 else 0.0
        vr = (bars[i].v / vol_ema[i]) if (math.isfinite(vol_ema[i]) and vol_ema[i] > 0) else 1.0
        vol_boost = math.tanh(0.6 * vr)
        x = max(-0.96, min(0.96, er_signed * (0.65 + 0.35 * vol_boost)))
        raw[i] = 0.5 * math.log((1.0 + x) / (1.0 - x))

    fish = ema_series(raw, 4)
    trig = ema_series(fish, 4)

    for i in range(105, n):
        if not (math.isfinite(fish[i]) and math.isfinite(trig[i]) and math.isfinite(fish[i - 1]) and math.isfinite(trig[i - 1]) and math.isfinite(ema100[i])):
            continue
        if fish[i - 1] <= trig[i - 1] and fish[i] > trig[i] and fish[i] < 0.8 and bars[i].c > ema100[i]:
            sig[i] = 1
        elif fish[i - 1] >= trig[i - 1] and fish[i] < trig[i] and fish[i] > -0.8 and bars[i].c < ema100[i]:
            sig[i] = -1
    return sig


EQUATIONS: List[Tuple[str, str, Callable[[List[Bar]], List[int]]]] = [
    ('EQ1_Kalman_Innov', 'Kalman Filter + Innovation Z-Score', eq1_kalman_innovation),
    ('EQ2_Kinetic_Squeeze', 'Kinetic Energy + Compression Release', eq2_kinetic_squeeze),
    ('EQ3_SuperSmooth_Laguerre', 'Ehlers SuperSmoother + Adaptive Laguerre', eq3_supersmoother_laguerre),
    ('EQ4_Wick_Absorption', 'Asymmetric Wick Absorption + CLV', eq4_asymmetric_absorption),
    ('EQ5_OU_Regime', 'Ornstein-Uhlenbeck Mean-Rev / Drift', eq5_ou_regime),
    ('EQ6_Parkinson_Curv', 'Parkinson Volatility Curvature', eq6_parkinson_curvature),
    ('EQ7_Entropy_Hull', 'Directional Entropy-Gated Hull', eq7_entropy_hull),
    ('EQ8_Fisher_Fractal', 'Fisher-Transformed Fractal Flow', eq8_fisher_fractal),
]


# ---------------------------------------------------------------------------
# Backtest Engine (Next-bar open, SL/TP 2:1 ATR AND Signal-Flip)
# ---------------------------------------------------------------------------

def sim_fixed_rr(bars: List[Bar], av: List[float], sig: List[int], start_i: int, end_i: int, sl_mult: float = 2.0, tp_mult: float = 4.0):
    """Mode A: Enter next-bar open with fixed ATR SL/TP (2R)."""
    trades = []
    pos = None  # (dir, entry, sl, tp, entry_i)
    for i in range(start_i, end_i):
        b = bars[i]
        if pos is not None:
            d, entry, sl, tp, ei = pos
            hit_sl = (b.l <= sl) if d == 1 else (b.h >= sl)
            hit_tp = (b.h >= tp) if d == 1 else (b.l <= tp)
            exit_p = None
            if hit_sl and hit_tp:
                exit_p = sl  # conservative
            elif hit_sl:
                exit_p = sl
            elif hit_tp:
                exit_p = tp
            if exit_p is not None:
                ret = ((exit_p - entry) / entry) if d == 1 else ((entry - exit_p) / entry)
                ret -= COST_RT
                trades.append(ret)
                pos = None
                continue

        if pos is None and sig[i] != 0 and i + 1 < end_i and math.isfinite(av[i]) and av[i] > 0:
            d = sig[i]
            entry = bars[i + 1].o
            if entry <= 0:
                continue
            sl = entry - sl_mult * av[i] if d == 1 else entry + sl_mult * av[i]
            tp = entry + tp_mult * av[i] if d == 1 else entry - tp_mult * av[i]
            pos = (d, entry, sl, tp, i + 1)

    return summarize_trades(trades)


def sim_flip(bars: List[Bar], sig: List[int], start_i: int, end_i: int):
    """Mode B: Pure directional signal-flip (measures raw equation edge)."""
    trades = []
    pos_d = 0
    entry = 0.0
    for i in range(start_i, end_i):
        s = sig[i]
        if s != 0 and s != pos_d and i + 1 < end_i:
            nxt_o = bars[i + 1].o
            if nxt_o <= 0:
                continue
            if pos_d != 0:
                ret = ((nxt_o - entry) / entry) if pos_d == 1 else ((entry - nxt_o) / entry)
                ret -= COST_RT
                trades.append(ret)
            pos_d = s
            entry = nxt_o
    return summarize_trades(trades)


def summarize_trades(trades: List[float]):
    n = len(trades)
    if n == 0:
        return {'trades': 0, 'win_rate': 0.0, 'pf': 0.0, 'total_ret': 0.0, 'max_dd': 0.0, 'sharpe': 0.0, 'expectancy': 0.0}
    wins = [t for t in trades if t > 0]
    losses = [t for t in trades if t <= 0]
    gross_win = sum(wins)
    gross_loss = abs(sum(losses))
    pf = (gross_win / gross_loss) if gross_loss > 1e-12 else (99.0 if gross_win > 0 else 0.0)

    eq = 1.0
    peak = 1.0
    max_dd = 0.0
    for t in trades:
        eq *= max(0.01, 1.0 + t)
        if eq > peak:
            peak = eq
        dd = (peak - eq) / peak
        if dd > max_dd:
            max_dd = dd

    mean_t = sum(trades) / n
    var_t = sum((t - mean_t) ** 2 for t in trades) / max(1, n - 1)
    std_t = math.sqrt(var_t)
    sharpe = (mean_t / std_t) * math.sqrt(n / 2.4) if std_t > 1e-12 else 0.0  # annualized approx over ~2.4 yrs OOS

    return {
        'trades': n,
        'win_rate': round(100.0 * len(wins) / n, 2),
        'pf': round(min(pf, 99.0), 3),
        'total_ret': round((eq - 1.0) * 100.0, 2),
        'max_dd': round(max_dd * 100.0, 2),
        'sharpe': round(sharpe, 2),
        'expectancy': round(mean_t * 100.0, 3),
    }


def main():
    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}

    summary_rows = []
    for eq_id, eq_name, fn in EQUATIONS:
        is_rr_list, oos_rr_list = [], []
        is_fl_list, oos_fl_list = [], []
        per_asset_oos = {}

        for sym in SYMBOLS:
            bars = datasets[sym]
            av = atrs[sym]
            sig = fn(bars)
            split = int(len(bars) * 0.60)

            is_rr = sim_fixed_rr(bars, av, sig, 0, split)
            oos_rr = sim_fixed_rr(bars, av, sig, split, len(bars))
            is_fl = sim_flip(bars, sig, 0, split)
            oos_fl = sim_flip(bars, sig, split, len(bars))

            is_rr_list.append(is_rr)
            oos_rr_list.append(oos_rr)
            is_fl_list.append(is_fl)
            oos_fl_list.append(oos_fl)
            per_asset_oos[sym] = {'rr': oos_rr, 'flip': oos_fl}

        def avg_metrics(lst):
            return {
                'trades': sum(x['trades'] for x in lst),
                'win_rate': round(sum(x['win_rate'] for x in lst) / len(lst), 2),
                'pf': round(sum(x['pf'] for x in lst) / len(lst), 3),
                'total_ret': round(sum(x['total_ret'] for x in lst) / len(lst), 2),
                'max_dd': round(sum(x['max_dd'] for x in lst) / len(lst), 2),
                'sharpe': round(sum(x['sharpe'] for x in lst) / len(lst), 2),
                'expectancy': round(sum(x['expectancy'] for x in lst) / len(lst), 3),
            }

        row = {
            'id': eq_id,
            'name': eq_name,
            'is_rr': avg_metrics(is_rr_list),
            'oos_rr': avg_metrics(oos_rr_list),
            'is_flip': avg_metrics(is_fl_list),
            'oos_flip': avg_metrics(oos_fl_list),
            'per_asset_oos': per_asset_oos,
        }
        summary_rows.append(row)

    # Sort by OOS Fixed-RR Profit Factor + Flip PF combined
    summary_rows.sort(key=lambda r: (r['oos_rr']['pf'] + r['oos_flip']['pf']), reverse=True)

    with (RESULTS_DIR / 'equations_summary.json').open('w') as f:
        json.dump(summary_rows, f, indent=2)

    print(f"{'ID':<25} | {'OOS-RR PF':>9} {'WR%':>6} {'Ret%':>8} {'DD%':>6} {'Tr':>4} | {'OOS-Flip PF':>11} {'Ret%':>8} {'DD%':>6} {'Tr':>4}")
    print('-' * 108)
    for r in summary_rows:
        orr = r['oos_rr']
        ofl = r['oos_flip']
        print(f"{r['id']:<25} | {orr['pf']:>9.3f} {orr['win_rate']:>6.1f} {orr['total_ret']:>8.1f} {orr['max_dd']:>6.1f} {orr['trades']:>4d} | {ofl['pf']:>11.3f} {ofl['total_ret']:>8.1f} {ofl['max_dd']:>6.1f} {ofl['trades']:>4d}")


if __name__ == '__main__':
    main()
