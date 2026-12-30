#!/usr/bin/env python3
"""Optimize W v3 (Low-Lag Adaptive Fusion + Anti-Chop Gate) on In-Sample to beat all schools on OOS."""
import json
import math

from test_equations import SYMBOLS, load_bars, atr_series, sim_fixed_rr, sim_flip
from hh_fr_epro_lab import build_epro, build_fr, build_hh
from w_v2_vs_schools import eval_sig, school_smc, school_wp, school_supertrend, school_ema_cross, OUT_DIR


def w_v3_signals(bars, hh, fr, er_fr, epro, er_ep, av, alpha_f=0.65, lead_k=0.65, vel_k=0.45, alpha_s=0.18, hyst=0.10, slope_min=0.04, lead_min=0.05):
    n = len(bars)
    fast = [math.nan] * n
    slow = [math.nan] * n
    sig = [0] * n
    pf = ps = pb = math.nan
    state = 0

    for i in range(n):
        a = av[i]
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(a) and a > 0):
            continue
        ef = er_fr[i] if math.isfinite(er_fr[i]) else 0.3
        ee = er_ep[i] if math.isfinite(er_ep[i]) else 0.3

        # Fast Green Line: ER-adaptive responsiveness + zero-lag velocity + FR-EPRO lead
        w_fr = 0.35 + ef * ef
        w_hh = 0.30 + 0.5 * (ef + ee)
        w_ep = 0.05 + 0.3 * ee * ee
        blend = (w_fr * fr[i] + w_hh * hh[i] + w_ep * epro[i]) / (w_fr + w_hh + w_ep)
        vel = (blend - pb) if math.isfinite(pb) else 0.0
        pb = blend
        lead = lead_k * a * math.tanh((fr[i] - epro[i]) / a)
        ft = blend + lead + vel_k * vel
        af_dyn = min(0.88, alpha_f + 0.20 * ef)
        pf = ft if not math.isfinite(pf) else (af_dyn * ft + (1.0 - af_dyn) * pf)
        fast[i] = pf

        # Slow Red Line: Consensus-Gravity with faster reversal snap
        vals = sorted([hh[i], fr[i], epro[i]])
        med = vals[1]
        spread = (vals[2] - vals[0]) / a
        cons = math.exp(-0.85 * spread)
        st = cons * (0.55 * fr[i] + 0.45 * med) + (1.0 - cons) * epro[i]
        al = alpha_s + 0.48 * cons
        ps = st if not math.isfinite(ps) else (al * st + (1.0 - al) * ps)
        slow[i] = ps

        if i >= 45 and math.isfinite(fast[i - 2]):
            band = hyst * a
            f_slope = (fast[i] - fast[i - 2]) / a
            fr_lead = (fr[i] - epro[i]) / a
            if state <= 0 and fast[i] > slow[i] + band and f_slope > slope_min and fr_lead > lead_min:
                state = 1
                sig[i] = 1
            elif state >= 0 and fast[i] < slow[i] - band and f_slope < -slope_min and fr_lead < -lead_min:
                state = -1
                sig[i] = -1

    return fast, slow, sig


def main():
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}
    base = {sym: (build_hh(b), *build_fr(b)[:2], *build_epro(b)[:2]) for sym, b in datasets.items()}

    # Search strictly on In-Sample (60%)
    cands = []
    for alpha_f in [0.55, 0.70]:
        for lead_k in [0.55, 0.75]:
            for alpha_s in [0.16, 0.22]:
                for hyst in [0.08, 0.14]:
                    for slope_min in [0.02, 0.06]:
                        for lead_min in [0.0, 0.08]:
                            smap = {}
                            for sym, bars in datasets.items():
                                _, _, s = w_v3_signals(bars, *base[sym], atrs[sym], alpha_f, lead_k, 0.45, alpha_s, hyst, slope_min, lead_min)
                                smap[sym] = s
                            m_is = eval_sig(datasets, atrs, smap, is_only=True)
                            if m_is['tr_rr'] >= 140 and m_is['tr_fl'] >= 140 and m_is['avg_lag'] <= 15.2:
                                score = (m_is['rr_pf'] * 1.4 + m_is['fl_pf'] * 1.2) - 0.01 * m_is['rr_dd'] - 0.03 * m_is['avg_lag']
                                cands.append((score, (alpha_f, lead_k, alpha_s, hyst, slope_min, lead_min), m_is, smap))

    cands.sort(key=lambda x: x[0], reverse=True)
    print(f'Found {len(cands)} IS candidates with lag <= 15.2')
    _, bp, best_is, best_smap = cands[0]
    print('Best IS Params (alpha_f, lead_k, alpha_s, hyst, slope_min, lead_min):', bp)
    print('Best IS Metrics:', best_is)

    # Full OOS comparison against all schools
    schools = {
        'W_v3 (Champion)': best_smap,
        'SMC (Sweep+BOS+FVG)': {sym: school_smc(datasets[sym], atrs[sym]) for sym in SYMBOLS},
        'EMA (20/50 Cross)': {sym: school_ema_cross(datasets[sym]) for sym in SYMBOLS},
        'Supertrend (10,3.0)': {sym: school_supertrend(datasets[sym], atrs[sym]) for sym in SYMBOLS},
        'WP (Smooth Gravity)': {sym: school_wp(datasets[sym], atrs[sym]) for sym in SYMBOLS},
    }

    rows = []
    for name, smap in schools.items():
        rows.append({'school': name, 'is': eval_sig(datasets, atrs, smap, is_only=True), 'oos': eval_sig(datasets, atrs, smap, is_only=False)})
    rows.sort(key=lambda r: r['oos']['rr_pf'] + r['oos']['fl_pf'], reverse=True)

    with (OUT_DIR / 'w_v3_vs_schools.json').open('w') as f:
        json.dump({'params': bp, 'comparison': rows}, f, indent=2)

    print(f"\n{'School / Indicator':<24} | {'Lag(bars)':>9} | {'OOS-2R PF':>9} {'Ret%':>7} {'DD%':>5} {'Tr':>4} | {'OOS-Flip PF':>11} {'Ret%':>7} {'Tr':>4}")
    print('-' * 102)
    for r in rows:
        o = r['oos']
        print(f"{r['school']:<24} | {o['avg_lag']:>9.2f} | {o['rr_pf']:>9.3f} {o['rr_ret']:>7.1f} {o['rr_dd']:>5.1f} {o['tr_rr']:>4d} | {o['fl_pf']:>11.3f} {o['fl_ret']:>7.1f} {o['tr_fl']:>4d}")


if __name__ == '__main__':
    main()
