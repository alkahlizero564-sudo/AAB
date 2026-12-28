#!/usr/bin/env python3
"""Optimize W v2 for low lag + high OOS edge, and benchmark against SMC, WP, Supertrend, and EMA 20/50."""
import json
import math
from PIL import Image, ImageDraw

from test_equations import SYMBOLS, load_bars, atr_series, ema_series, sim_fixed_rr, sim_flip
from hh_fr_epro_lab import build_epro, build_fr, build_hh
from dual_line_lab import dual_d3, crossover_signals
from render_visual_styles import OUT_DIR, load_font, draw_candles, base_canvas


# ---------------------------------------------------------------------------
# Low-Lag W v2 Candidates (from HH, FR, EPRO)
# ---------------------------------------------------------------------------

def w_v2_lines(bars, hh, fr, er_fr, epro, er_ep, av, alpha_f=0.68, lead_k=0.60, vel_k=0.45, alpha_s_base=0.22, alpha_s_span=0.35):
    n = len(bars)
    fast = [math.nan] * n
    slow = [math.nan] * n
    pf = math.nan
    ps = math.nan
    prev_blend = math.nan

    for i in range(n):
        a = av[i]
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(a) and a > 0):
            continue
        ef = er_fr[i] if math.isfinite(er_fr[i]) else 0.3
        ee = er_ep[i] if math.isfinite(er_ep[i]) else 0.3

        # Fast Green Line: ER-weighted blend + lead-lag projection + zero-lag velocity boost
        w_fr = 0.35 + ef * ef
        w_hh = 0.35 + 0.5 * (ef + ee)
        w_ep = 0.10 + 0.5 * ee * ee
        blend = (w_fr * fr[i] + w_hh * hh[i] + w_ep * epro[i]) / (w_fr + w_hh + w_ep)
        vel = (blend - prev_blend) if math.isfinite(prev_blend) else 0.0
        prev_blend = blend
        lead = lead_k * a * math.tanh((fr[i] - epro[i]) / a)
        f_target = blend + lead + vel_k * vel
        pf = f_target if not math.isfinite(pf) else (alpha_f * f_target + (1.0 - alpha_f) * pf)
        fast[i] = pf

        # Slow Red Line: Medium-fast consensus anchor (avoids freezing in trends)
        vals = sorted([hh[i], fr[i], epro[i]])
        med = vals[1]
        spread = (vals[2] - vals[0]) / a
        cons = math.exp(-0.7 * spread)
        s_target = cons * (0.50 * hh[i] + 0.50 * med) + (1.0 - cons) * (0.55 * epro[i] + 0.45 * hh[i])
        al_s = alpha_s_base + alpha_s_span * cons
        ps = s_target if not math.isfinite(ps) else (al_s * s_target + (1.0 - al_s) * ps)
        slow[i] = ps

    return fast, slow


# ---------------------------------------------------------------------------
# Benchmark Schools: WP, SMC (Sweep+BOS+OB/FVG), Supertrend, EMA 20/50
# ---------------------------------------------------------------------------

def school_wp(bars, av):
    """Faithful port of WP (Smooth Gravity Line) from lib/analysis/wp_indicator.dart."""
    n = len(bars)
    sig = [0] * n
    if n < 40:
        return sig
    seed = sum(b.c for b in bars[:21]) / 21.0
    fast = core = prev_line = seed
    bias = 0.0
    state = None
    out_state = 0
    for i in range(21, n):
        net = abs(bars[i].c - bars[i - 14].c)
        s = sum(abs(bars[k].c - bars[k - 1].c) for k in range(i - 13, i + 1))
        er = min(1.0, net / s) if s > 0 else 0.0
        a = av[i] if (math.isfinite(av[i]) and av[i] > 0) else max(bars[i].h - bars[i].l, 1e-8)
        fast = fast + (0.04 + 0.46 * er * er) * (bars[i].c - fast)
        core = core + (2.0 / 46.0) * (fast - core)
        tb = math.tanh((bars[i].c - core) / (1.2 * a))
        bias = bias + 0.08 * (tb - bias)
        raw = core + 2.6 * a * bias
        line = prev_line + 0.25 * (raw - prev_line)
        prev_line = line
        if i >= 35:
            if state is None:
                state = bars[i].c >= line
            elif state and bars[i].c < line - 0.20 * a:
                state = False
            elif (not state) and bars[i].c > line + 0.20 * a:
                state = True
            cur = 1 if state else -1
            if cur != out_state:
                out_state = cur
                sig[i] = cur
    return sig


def school_smc(bars, av, bos_lb=20, sweep_lb=12):
    """SMC School: Liquidity Sweep + Break of Structure (BOS) + Order Block / FVG Retest."""
    n = len(bars)
    sig = [0] * n
    zones = []  # (dir, top, bot, start_i)
    for i in range(bos_lb + 5, n):
        a = av[i] if (math.isfinite(av[i]) and av[i] > 0) else 0.0
        if a <= 0:
            continue
        # Detect BOS + FVG + Sweep
        hi_prev = max(b.h for b in bars[i - bos_lb : i])
        lo_prev = min(b.l for b in bars[i - bos_lb : i])
        # Bullish BOS with FVG
        if bars[i].c > hi_prev and i >= 2 and bars[i].l > bars[i - 2].h + 0.1 * a:
            sw_lo = min(b.l for b in bars[max(0, i - sweep_lb) : i])
            if sw_lo < lo_prev + 0.5 * a:
                zones.append((1, bars[i - 2].h, bars[i - 1].l, i))
        # Bearish BOS with FVG
        elif bars[i].c < lo_prev and i >= 2 and bars[i].h < bars[i - 2].l - 0.1 * a:
            sw_hi = max(b.h for b in bars[max(0, i - sweep_lb) : i])
            if sw_hi > hi_prev - 0.5 * a:
                zones.append((-1, bars[i - 1].h, bars[i - 2].l, i))

        # Check zone mitigation/entry
        kept = []
        for d, top, bot, zi in zones:
            if i - zi > 60:
                continue
            if d == 1:
                if bars[i].l <= top and bars[i].c >= bot and bars[i].c > bars[i].o:
                    sig[i] = 1
                    continue  # used
            else:
                if bars[i].h >= bot and bars[i].c <= top and bars[i].c < bars[i].o:
                    sig[i] = -1
                    continue
            kept.append((d, top, bot, zi))
        zones = kept[-10:]
    return sig


def school_supertrend(bars, av, mult=3.0):
    n = len(bars)
    sig = [0] * n
    upper = [math.nan] * n
    lower = [math.nan] * n
    st = 1
    for i in range(15, n):
        a = av[i]
        if not (math.isfinite(a) and a > 0):
            continue
        hl2 = 0.5 * (bars[i].h + bars[i].l)
        bu = hl2 + mult * a
        bl = hl2 - mult * a
        upper[i] = min(bu, upper[i - 1]) if (math.isfinite(upper[i - 1]) and bars[i - 1].c <= upper[i - 1]) else bu
        lower[i] = max(bl, lower[i - 1]) if (math.isfinite(lower[i - 1]) and bars[i - 1].c >= lower[i - 1]) else bl
        if st == 1 and bars[i].c < lower[i]:
            st = -1
            sig[i] = -1
        elif st == -1 and bars[i].c > upper[i]:
            st = 1
            sig[i] = 1
    return sig


def school_ema_cross(bars):
    closes = [b.c for b in bars]
    e20 = ema_series(closes, 20)
    e50 = ema_series(closes, 50)
    sig = [0] * len(bars)
    state = 0
    for i in range(55, len(bars)):
        if state <= 0 and e20[i] > e50[i]:
            state = 1; sig[i] = 1
        elif state >= 0 and e20[i] < e50[i]:
            state = -1; sig[i] = -1
    return sig


def measure_avg_lag(bars, sig, pivot_k=6):
    """Average bars between confirmed local pivot (high/low) and the next matching signal."""
    n = len(bars)
    lags = []
    for p in range(pivot_k, n - pivot_k):
        is_pl = all(bars[p].l < bars[j].l for j in range(p - pivot_k, p + pivot_k + 1) if j != p)
        is_ph = all(bars[p].h > bars[j].h for j in range(p - pivot_k, p + pivot_k + 1) if j != p)
        if is_pl:
            for j in range(p, min(n, p + 35)):
                if sig[j] == 1:
                    lags.append(j - p)
                    break
        elif is_ph:
            for j in range(p, min(n, p + 35)):
                if sig[j] == -1:
                    lags.append(j - p)
                    break
    return round(sum(lags) / len(lags), 2) if lags else 99.0


def eval_sig(datasets, atrs, sig_map, is_only=False):
    rr_pfs, rr_rets, rr_dds, fl_pfs, fl_rets, tr_rr, tr_fl, lags = [], [], [], [], [], 0, 0, []
    for sym, bars in datasets.items():
        av = atrs[sym]
        sig = sig_map[sym]
        split = int(len(bars) * 0.60)
        s_i, e_i = (0, split) if is_only else (split, len(bars))
        rr = sim_fixed_rr(bars, av, sig, s_i, e_i)
        fl = sim_flip(bars, sig, s_i, e_i)
        rr_pfs.append(rr['pf']); rr_rets.append(rr['total_ret']); rr_dds.append(rr['max_dd'])
        fl_pfs.append(fl['pf']); fl_rets.append(fl['total_ret'])
        tr_rr += rr['trades']; tr_fl += fl['trades']
        lags.append(measure_avg_lag(bars[s_i:e_i], sig[s_i:e_i]))
    return {
        'rr_pf': round(sum(rr_pfs) / 4, 3),
        'rr_ret': round(sum(rr_rets) / 4, 2),
        'rr_dd': round(sum(rr_dds) / 4, 2),
        'fl_pf': round(sum(fl_pfs) / 4, 3),
        'fl_ret': round(sum(fl_rets) / 4, 2),
        'tr_rr': tr_rr,
        'tr_fl': tr_fl,
        'avg_lag': round(sum(lags) / 4, 2),
    }


def main():
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}
    base = {}
    for sym, bars in datasets.items():
        epro, er_ep, _ = build_epro(bars)
        fr, er_fr, _ = build_fr(bars)
        hh = build_hh(bars)
        base[sym] = (hh, fr, er_fr, epro, er_ep)

    # Tune low-lag W v2 strictly on In-Sample (60%)
    best = None
    for alpha_f in [0.60, 0.72]:
        for lead_k in [0.45, 0.65]:
            for vel_k in [0.25, 0.45]:
                for alpha_s_base in [0.20, 0.28]:
                    sig_map = {}
                    for sym, bars in datasets.items():
                        hh, fr, er_fr, epro, er_ep = base[sym]
                        f, s = w_v2_lines(bars, hh, fr, er_fr, epro, er_ep, atrs[sym], alpha_f, lead_k, vel_k, alpha_s_base, 0.35)
                        sig_map[sym] = crossover_signals(f, s, atrs[sym], hyst=0.04)
                    m_is = eval_sig(datasets, atrs, sig_map, is_only=True)
                    score = (m_is['rr_pf'] + m_is['fl_pf']) - 0.03 * m_is['avg_lag']
                    if best is None or score > best[0]:
                        best = (score, (alpha_f, lead_k, vel_k, alpha_s_base), m_is, sig_map)

    _, bp, _, w2_sigs = best
    print('Best Low-Lag W v2 Params (alpha_f, lead_k, vel_k, alpha_s_base):', bp)

    # Compare all schools on OOS (40%)
    schools = {
        'W_v2 (Low-Lag)': w2_sigs,
        'W_v1 (Current)': {
            sym: crossover_signals(*dual_d3(datasets[sym], *base[sym], atrs[sym]), atrs[sym], hyst=0.05)
            for sym in SYMBOLS
        },
        'WP (Smooth Gravity)': {sym: school_wp(datasets[sym], atrs[sym]) for sym in SYMBOLS},
        'SMC (Sweep+BOS+FVG)': {sym: school_smc(datasets[sym], atrs[sym]) for sym in SYMBOLS},
        'Supertrend (10,3.0)': {sym: school_supertrend(datasets[sym], atrs[sym]) for sym in SYMBOLS},
        'EMA (20/50 Cross)': {sym: school_ema_cross(datasets[sym]) for sym in SYMBOLS},
    }

    rows = []
    for name, smap in schools.items():
        m_oos = eval_sig(datasets, atrs, smap, is_only=False)
        m_is = eval_sig(datasets, atrs, smap, is_only=True)
        rows.append({'school': name, 'is': m_is, 'oos': m_oos})

    rows.sort(key=lambda r: r['oos']['rr_pf'] + r['oos']['fl_pf'], reverse=True)
    with (OUT_DIR / 'w_v2_vs_schools.json').open('w') as f:
        json.dump({'params': bp, 'comparison': rows}, f, indent=2)

    print(f"\n{'School / Indicator':<24} | {'Lag(bars)':>9} | {'OOS-2R PF':>9} {'Ret%':>7} {'DD%':>5} {'Tr':>4} | {'OOS-Flip PF':>11} {'Ret%':>7} {'Tr':>4}")
    print('-' * 102)
    for r in rows:
        o = r['oos']
        print(f"{r['school']:<24} | {o['avg_lag']:>9.2f} | {o['rr_pf']:>9.3f} {o['rr_ret']:>7.1f} {o['rr_dd']:>5.1f} {o['tr_rr']:>4d} | {o['fl_pf']:>11.3f} {o['fl_ret']:>7.1f} {o['tr_fl']:>4d}")

    # Render W v2 vs W v1 visual comparison on BTCUSDT 4h
    bars = datasets['BTCUSDT']
    av = atrs['BTCUSDT']
    hh, fr, er_fr, epro, er_ep = base['BTCUSDT']
    f1, s1 = dual_d3(bars, hh, fr, er_fr, epro, er_ep, av)
    f2, s2 = w_v2_lines(bars, hh, fr, er_fr, epro, er_ep, av, *bp)

    start, end = len(bars) - 160, len(bars)
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1280, 680,
        'W v2 (Low-Lag) vs W v1 (Old) on BTCUSDT 4h (OOS)',
        'Solid Green/Red = W v2 (fast response) | Dashed/Dim = W v1 (old lagging slow line)',
        bars, start, end, lo, hi
    )
    draw_candles(draw, bars, start, end, px, py, plot_w)

    for i in range(start + 1, end):
        # Old W v1 dim
        if math.isfinite(s1[i]) and math.isfinite(s1[i - 1]):
            draw.line([(px(i - 1), py(s1[i - 1])), (px(i), py(s1[i]))], fill=(148, 163, 184, 110), width=1)
        # New W v2 bright
        if math.isfinite(s2[i]) and math.isfinite(s2[i - 1]):
            draw.line([(px(i - 1), py(s2[i - 1])), (px(i), py(s2[i]))], fill=(244, 63, 94, 240), width=2)
        if math.isfinite(f2[i]) and math.isfinite(f2[i - 1]):
            draw.line([(px(i - 1), py(f2[i - 1])), (px(i), py(f2[i]))], fill=(16, 235, 165, 255), width=3)

    img.convert('RGB').save(OUT_DIR / 'w_v2_vs_v1_btc.png')


if __name__ == '__main__':
    main()
