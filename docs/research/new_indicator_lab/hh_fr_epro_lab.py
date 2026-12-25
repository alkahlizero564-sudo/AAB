#!/usr/bin/env python3
"""Lab for building a new moving-line indicator from HH, FR, and EPRO."""
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw

from test_equations import (
    SYMBOLS,
    load_bars,
    atr_series,
    ema_series,
    sim_fixed_rr,
    sim_flip,
)
from render_visual_styles import OUT_DIR, load_font, draw_candles, base_canvas


# ---------------------------------------------------------------------------
# Faithful Python ports of EPRO, FR, and HH from Dart
# ---------------------------------------------------------------------------

def build_epro(bars):
    n = len(bars)
    avg = [math.nan] * n
    er = [math.nan] * n
    scale = [math.nan] * n
    if n < 30:
        return avg, er, scale
    closes = [b.c for b in bars]

    for i in range(10, n):
        path = sum(abs(closes[j] - closes[j - 1]) for j in range(i - 9, i + 1))
        net = abs(closes[i] - closes[i - 10])
        er[i] = max(0.0, min(1.0, net / path)) if path > 0 else 0.0

    for i in range(20, n):
        ch = sorted(abs(closes[j] - closes[j - 1]) for j in range(i - 19, i + 1))
        scale[i] = 0.5 * (ch[9] + ch[10])

    avg[29] = sum(closes[:30]) / 30.0
    a_fast = 2.0 / 4.0
    a_slow = 2.0 / 31.0
    for i in range(30, n):
        s = scale[i]
        e = er[i]
        prev = avg[i - 1]
        if not (math.isfinite(s) and math.isfinite(e) and math.isfinite(prev)):
            continue
        alpha = a_slow + (a_fast - a_slow) * e * e
        rng = 2.5 * s
        eps = max(1e-12, abs(closes[i]) * 1e-12)
        norm = (closes[i] - prev) / (rng + eps)
        avg[i] = prev + alpha * rng * math.tanh(norm)
    return avg, er, scale


def build_fr(bars):
    n = len(bars)
    avg = [math.nan] * n
    er = [math.nan] * n
    scale = [math.nan] * n
    if n < 12:
        return avg, er, scale
    closes = [b.c for b in bars]

    for i in range(5, n):
        path = sum(abs(closes[j] - closes[j - 1]) for j in range(i - 4, i + 1))
        net = abs(closes[i] - closes[i - 5])
        er[i] = max(0.0, min(1.0, net / path)) if path > 0 else 0.0

    for i in range(10, n):
        ch = sorted(abs(closes[j] - closes[j - 1]) for j in range(i - 9, i + 1))
        scale[i] = 0.5 * (ch[4] + ch[5])

    avg[11] = sum(closes[:12]) / 12.0
    for i in range(12, n):
        s = scale[i]
        e = er[i]
        prev = avg[i - 1]
        if not (math.isfinite(s) and math.isfinite(e) and math.isfinite(prev)):
            continue
        alpha = 0.25 + (0.90 - 0.25) * e * e
        rng = 1.5 * s
        eps = max(1e-12, abs(closes[i]) * 1e-12)
        norm = (closes[i] - prev) / (rng + eps)
        avg[i] = prev + alpha * rng * math.tanh(norm)
    return avg, er, scale


def sma_series(vals, period):
    n = len(vals)
    out = [math.nan] * n
    for i in range(period - 1, n):
        w = vals[i - period + 1 : i + 1]
        if all(math.isfinite(x) for x in w):
            out[i] = sum(w) / period
    return out


def build_hh(bars, p=20, fast=2, slow=30):
    n = len(bars)
    out = [math.nan] * n
    if n == 0:
        return out
    close = [b.c for b in bars]
    av = atr_series(bars, 14)

    er = [0.0] * n
    for i in range(p, n):
        vol = sum(abs(close[j] - close[j - 1]) for j in range(i - p + 1, i + 1))
        er[i] = min(1.0, abs(close[i] - close[i - p]) / vol) if vol > 0 else 0.0

    kama = [math.nan] * n
    kama[0] = close[0]
    fa, sa = 2.0 / (fast + 1), 2.0 / (slow + 1)
    for i in range(1, n):
        sc = er[i] * (fa - sa) + sa
        kama[i] = kama[i - 1] + sc * sc * (close[i] - kama[i - 1])

    base = ema_series(close, p)
    smooth_er = ema_series(er, 3)
    atr_mean = sma_series(av, 30)

    zero_lag = [math.nan] * n
    alpha_raw = [math.nan] * n
    velocity = [math.nan] * n
    half_p = (p - 1) // 2

    for i in range(n):
        e = smooth_er[i] if math.isfinite(smooth_er[i]) else er[i]
        a = av[i]
        if math.isfinite(kama[i]) and math.isfinite(a) and i >= half_p:
            corr = max(-0.60 * a, min(0.60 * a, 0.35 * (close[i] - close[i - half_p]) * e))
            zero_lag[i] = kama[i] + corr
        else:
            zero_lag[i] = kama[i]

        ratio = (max(0.0, min(2.0, a / atr_mean[i])) / 2.0) if (math.isfinite(a) and math.isfinite(atr_mean[i]) and atr_mean[i] != 0) else 1.0
        factor = max(0.0, min(1.0, 0.85 * e + 0.15 * ratio))
        alpha_raw[i] = sa + factor * (fa - sa)
        if i >= 5 and math.isfinite(base[i]) and math.isfinite(base[i - 5]):
            velocity[i] = (base[i] - base[i - 5]) / 5.0

    alpha = ema_series(alpha_raw, 3)
    smooth_vel = ema_series(velocity, 5)
    volatility = [math.nan] * n
    for i in range(n):
        if i == 0:
            volatility[i] = close[i]
        else:
            al = alpha[i] if math.isfinite(alpha[i]) else sa
            volatility[i] = al * close[i] + (1.0 - al) * volatility[i - 1]
        if math.isfinite(base[i]) and math.isfinite(av[i]):
            sv = smooth_vel[i] if math.isfinite(smooth_vel[i]) else 0.0
            e = smooth_er[i] if math.isfinite(smooth_er[i]) else er[i]
            pred = max(-0.70 * av[i], min(0.70 * av[i], 2.0 * sv * e))
            predictive = base[i] + 0.65 * pred
            vals = sorted([zero_lag[i], volatility[i], predictive])
            if all(math.isfinite(v) for v in vals):
                out[i] = vals[1]
    return out


# ---------------------------------------------------------------------------
# 6 New Moving-Line Equations combining HH, FR, and EPRO
# ---------------------------------------------------------------------------

def line_l1_consensus_gravity(bars, hh, fr, epro, av):
    """L1: Consensus-Gravity Adaptive Line (tracks fast median in consensus, anchors to EPRO in chop)."""
    n = len(bars)
    line = [math.nan] * n
    prev = math.nan
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        vals = sorted([hh[i], fr[i], epro[i]])
        med = vals[1]
        spread = (vals[2] - vals[0]) / av[i]
        consensus = math.exp(-0.9 * spread)  # 1 when tight, ->0 when wide
        target = consensus * (0.55 * fr[i] + 0.45 * med) + (1.0 - consensus) * epro[i]
        alpha = 0.12 + 0.48 * consensus
        prev = target if not math.isfinite(prev) else (alpha * target + (1.0 - alpha) * prev)
        line[i] = prev
    return line


def line_l2_efficiency_fusion(bars, hh, fr, er_fr, epro, er_epro, av):
    """L2: Efficiency-Weighted Harmonic Fusion + Lead-Lag Projection."""
    n = len(bars)
    line = [math.nan] * n
    prev = math.nan
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        ef = er_fr[i] if math.isfinite(er_fr[i]) else 0.3
        ee = er_epro[i] if math.isfinite(er_epro[i]) else 0.3
        w_fr = 0.2 + ef * ef
        w_ep = 0.2 + ee * ee
        w_hh = 0.3 + 0.5 * (ef + ee)
        blend = (w_fr * fr[i] + w_ep * epro[i] + w_hh * hh[i]) / (w_fr + w_ep + w_hh)
        lead = 0.45 * av[i] * math.tanh((fr[i] - epro[i]) / av[i])
        target = blend + lead
        prev = target if not math.isfinite(prev) else (0.35 * target + 0.65 * prev)
        line[i] = prev
    return line


def line_l3_kalman_trisensor(bars, hh, fr, epro, av):
    """L3: Kalman-Fused Tri-Sensor Line (EPRO prior, HH velocity, FR measurement)."""
    n = len(bars)
    line = [math.nan] * n
    x = math.nan
    v = 0.0
    p = 1.0
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        a = av[i]
        if not math.isfinite(x):
            x = epro[i]
            line[i] = x
            continue
        # Predict with structural drift from HH-EPRO
        drift = 0.15 * (hh[i] - epro[i])
        x_pred = 0.85 * x + 0.15 * epro[i] + 0.5 * v + drift
        q = (0.20 * a) ** 2
        p_pred = p + q

        spread = abs(fr[i] - hh[i]) / a
        r_meas = ((0.35 + 0.65 * spread) * a) ** 2
        k = p_pred / (p_pred + r_meas)
        innov = fr[i] - x_pred
        x = x_pred + k * innov
        v = 0.6 * v + 0.4 * (x - line[i - 1] if math.isfinite(line[i - 1]) else 0.0)
        p = (1.0 - k) * p_pred
        line[i] = x
    return line


def line_l4_median_spring(bars, hh, fr, epro, av):
    """L4: Geometric-Median + Nonlinear Consensus Spring + 2-Pole SuperSmoother."""
    n = len(bars)
    raw = [math.nan] * n
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        med = sorted([hh[i], fr[i], epro[i]])[1]
        d1 = fr[i] - epro[i]
        d2 = hh[i] - epro[i]
        spring = 0.0
        if d1 * d2 > 0:  # aligned
            spring = (1.0 if d1 > 0 else -1.0) * min(abs(d1), abs(d2)) * 0.45
        raw[i] = med + spring

    # 2-pole SuperSmoother (T=8)
    period = 8.0
    a1 = math.exp(-1.414 * math.pi / period)
    b1 = 2.0 * a1 * math.cos(1.414 * math.pi / period)
    c2, c3 = b1, -(a1 * a1)
    c1 = 1.0 - c2 - c3
    out = [math.nan] * n
    for i in range(2, n):
        if not math.isfinite(raw[i]):
            continue
        if not (math.isfinite(out[i - 1]) and math.isfinite(out[i - 2])):
            out[i] = raw[i]
        else:
            r_prev = raw[i - 1] if math.isfinite(raw[i - 1]) else raw[i]
            out[i] = c1 * 0.5 * (raw[i] + r_prev) + c2 * out[i - 1] + c3 * out[i - 2]
    return out


def line_l5_regime_ratchet(bars, hh, fr, epro, av):
    """L5: Ribbon-Envelope Midline with Regime Lock & Ratchet."""
    n = len(bars)
    line = [math.nan] * n
    prev = math.nan
    state = 0
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        a = av[i]
        c = bars[i].c
        hi_env = max(hh[i], fr[i], epro[i])
        lo_env = min(hh[i], fr[i], epro[i])
        mid = 0.5 * (hh[i] + fr[i])

        if c > hi_env + 0.10 * a:
            state = 1
        elif c < lo_env - 0.10 * a:
            state = -1

        if not math.isfinite(prev):
            prev = mid
        elif state == 1:
            # Ratchet up smoothly, resist dropping during pullbacks
            target = min(mid, epro[i]) if mid < prev else (0.6 * mid + 0.4 * epro[i])
            prev = max(prev - 0.15 * a, 0.45 * target + 0.55 * prev)
        elif state == -1:
            target = max(mid, epro[i]) if mid > prev else (0.6 * mid + 0.4 * epro[i])
            prev = min(prev + 0.15 * a, 0.45 * target + 0.55 * prev)
        else:
            prev = 0.25 * epro[i] + 0.75 * prev
        line[i] = prev
    return line


def line_l6_entropy_damped(bars, hh, fr, epro, av):
    """L6: Disagreement-Damped Tri-Line Blend (45% FR + 35% HH + 20% EPRO)."""
    n = len(bars)
    line = [math.nan] * n
    prev = math.nan
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        blend = 0.45 * fr[i] + 0.35 * hh[i] + 0.20 * epro[i]
        # Disagreement penalty
        disagree = (abs(fr[i] - hh[i]) + abs(hh[i] - epro[i]) + abs(fr[i] - epro[i])) / (3.0 * av[i])
        alpha = max(0.08, min(0.55, 0.50 * math.exp(-1.1 * disagree)))
        prev = blend if not math.isfinite(prev) else (alpha * blend + (1.0 - alpha) * prev)
        line[i] = prev
    return line


# ---------------------------------------------------------------------------
# Signal Extraction from Moving Line
# ---------------------------------------------------------------------------

def signals_price_vs_line(bars, line, av, hyst=0.20):
    n = len(bars)
    sig = [0] * n
    state = 0
    for i in range(40, n):
        if not (math.isfinite(line[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        band = hyst * av[i]
        if state <= 0 and bars[i].c > line[i] + band:
            state = 1
            sig[i] = 1
        elif state >= 0 and bars[i].c < line[i] - band:
            state = -1
            sig[i] = -1
    return sig


def signals_line_slope(bars, line, av, min_slope_atr=0.03):
    n = len(bars)
    sig = [0] * n
    state = 0
    for i in range(40, n):
        if not (math.isfinite(line[i]) and math.isfinite(line[i - 1]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        slope = (line[i] - line[i - 1]) / av[i]
        if state <= 0 and slope > min_slope_atr and bars[i].c > line[i]:
            state = 1
            sig[i] = 1
        elif state >= 0 and slope < -min_slope_atr and bars[i].c < line[i]:
            state = -1
            sig[i] = -1
    return sig


def main():
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}
    base_lines = {}
    for sym, bars in datasets.items():
        epro, er_ep, _ = build_epro(bars)
        fr, er_fr, _ = build_fr(bars)
        hh = build_hh(bars)
        base_lines[sym] = (hh, fr, er_fr, epro, er_ep)

    builders = [
        ('L1_Consensus_Gravity', lambda b, d, a: line_l1_consensus_gravity(b, d[0], d[1], d[3], a)),
        ('L2_Efficiency_Fusion', lambda b, d, a: line_l2_efficiency_fusion(b, d[0], d[1], d[2], d[3], d[4], a)),
        ('L3_Kalman_TriSensor', lambda b, d, a: line_l3_kalman_trisensor(b, d[0], d[1], d[3], a)),
        ('L4_Median_Spring', lambda b, d, a: line_l4_median_spring(b, d[0], d[1], d[3], a)),
        ('L5_Regime_Ratchet', lambda b, d, a: line_l5_regime_ratchet(b, d[0], d[1], d[3], a)),
        ('L6_Entropy_Damped', lambda b, d, a: line_l6_entropy_damped(b, d[0], d[1], d[3], a)),
    ]

    results = []
    for lid, fn in builders:
        for mode_name, sig_fn in [('PriceVsLine', signals_price_vs_line), ('SlopeFlip', signals_line_slope)]:
            is_rr, oos_rr, is_fl, oos_fl = [], [], [], []
            per_asset = {}
            for sym in SYMBOLS:
                bars = datasets[sym]
                av = atrs[sym]
                line = fn(bars, base_lines[sym], av)
                sig = sig_fn(bars, line, av)
                split = int(len(bars) * 0.60)
                ir = sim_fixed_rr(bars, av, sig, 0, split)
                orr = sim_fixed_rr(bars, av, sig, split, len(bars))
                ifl = sim_flip(bars, sig, 0, split)
                ofl = sim_flip(bars, sig, split, len(bars))
                is_rr.append(ir); oos_rr.append(orr)
                is_fl.append(ifl); oos_fl.append(ofl)
                per_asset[sym] = {'rr': orr, 'flip': ofl}

            def avg(lst):
                return {
                    'pf': round(sum(x['pf'] for x in lst) / 4, 3),
                    'ret': round(sum(x['total_ret'] for x in lst) / 4, 2),
                    'dd': round(sum(x['max_dd'] for x in lst) / 4, 2),
                    'wr': round(sum(x['win_rate'] for x in lst) / 4, 2),
                    'tr': sum(x['trades'] for x in lst),
                }

            results.append({
                'id': f'{lid}__{mode_name}',
                'line_id': lid,
                'mode': mode_name,
                'is_rr': avg(is_rr),
                'oos_rr': avg(oos_rr),
                'is_fl': avg(is_fl),
                'oos_fl': avg(oos_fl),
                'per_asset': per_asset,
            })

    results.sort(key=lambda r: r['oos_rr']['pf'] + r['oos_fl']['pf'], reverse=True)
    with (OUT_DIR / 'hh_fr_epro_lines_summary.json').open('w') as f:
        json.dump(results, f, indent=2)

    print(f"{'Line + Signal Mode':<36} | {'OOS-2R PF':>9} {'Ret%':>7} {'DD%':>5} {'Tr':>4} | {'OOS-Flip PF':>11} {'Ret%':>7} {'DD%':>5} {'Tr':>4}")
    print('-' * 105)
    for r in results:
        orr, ofl = r['oos_rr'], r['oos_fl']
        print(f"{r['id']:<36} | {orr['pf']:>9.3f} {orr['ret']:>7.1f} {orr['dd']:>5.1f} {orr['tr']:>4d} | {ofl['pf']:>11.3f} {ofl['ret']:>7.1f} {ofl['dd']:>5.1f} {ofl['tr']:>4d}")

    # Render preview of the top line on BTCUSDT 4h
    top = results[0]
    top_lid = top['line_id']
    top_fn = dict(builders)[top_lid]
    bars = datasets['BTCUSDT']
    av = atrs['BTCUSDT']
    top_line = top_fn(bars, base_lines['BTCUSDT'], av)
    start, end = len(bars) - 180, len(bars)
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1280, 680,
        f'New Moving Line ({top_lid}): BTCUSDT 4h (OOS)',
        'Built from HH + FR + EPRO | Color shifts by trend state (Bullish Cyan / Bearish Rose)',
        bars, start, end, lo, hi
    )
    draw_candles(draw, bars, start, end, px, py, plot_w)
    for i in range(start + 1, end):
        if math.isfinite(top_line[i]) and math.isfinite(top_line[i - 1]):
            bull = bars[i].c >= top_line[i]
            col = (16, 225, 175, 255) if bull else (244, 63, 94, 255)
            glow = (16, 225, 175, 60) if bull else (244, 63, 94, 60)
            p0, p1 = (px(i - 1), py(top_line[i - 1])), (px(i), py(top_line[i]))
            odraw.line([p0, p1], fill=glow, width=8)
            draw.line([p0, p1], fill=col, width=3)

    img = Image.alpha_composite(img, ov)
    img.convert('RGB').save(OUT_DIR / 'hh_fr_epro_top_line.png')


if __name__ == '__main__':
    main()
