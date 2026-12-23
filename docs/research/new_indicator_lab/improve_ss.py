#!/usr/bin/env python3
"""Fast SS v2 lab: precomputes series once per asset, tunes on IS (60%), validates on OOS (40%)."""
import json
import math

from test_equations import (
    SYMBOLS,
    load_bars,
    atr_series,
    hma_series,
    ema_series,
    sim_fixed_rr,
    sim_flip,
)
from tune_final_equation import eval_params, OUT_DIR


def precompute_asset(bars):
    n = len(bars)
    closes = [b.c for b in bars]
    av = atr_series(bars, 14)
    vol_ema = ema_series([b.v for b in bars], 20)
    ema100 = ema_series(closes, 100)
    hma_map = {21: hma_series(closes, 21), 34: hma_series(closes, 34)}

    # Fisher Fractal Flow (er_len=14)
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

    # Shannon directional entropy (ent_win=20)
    ent = [1.0] * n
    log3 = math.log(3.0)
    for i in range(25, n):
        counts = [0, 0, 0]
        for k in range(i - 19, i + 1):
            ak = av[k]
            r = (bars[k].c - bars[k - 1].c) / ak if (math.isfinite(ak) and ak > 0) else 0.0
            if r > 0.25:
                counts[2] += 1
            elif r < -0.25:
                counts[0] += 1
            else:
                counts[1] += 1
        e_val = 0.0
        for c in counts:
            if c > 0:
                p = c / 20.0
                e_val -= p * math.log(p)
        ent[i] = e_val / log3

    return {'bars': bars, 'av': av, 'ema100': ema100, 'hma': hma_map, 'fish': fish, 'ent': ent}


def signals_from_pre(pre, hma_len, ent_max, atr_band, max_ext, fish_min, use_ema, req_slope, min_gap=8):
    bars = pre['bars']
    n = len(bars)
    av = pre['av']
    ema100 = pre['ema100']
    hma = pre['hma'][hma_len]
    fish = pre['fish']
    ent = pre['ent']

    sig = [0] * n
    state = 0
    last_i = -999
    for i in range(105, n):
        a = av[i]
        if not (
            math.isfinite(hma[i]) and math.isfinite(hma[i - 1])
            and math.isfinite(a) and a > 0
            and math.isfinite(fish[i]) and math.isfinite(fish[i - 1])
            and math.isfinite(ema100[i]) and math.isfinite(ema100[i - 1])
        ):
            continue
        if ent[i] > ent_max or (i - last_i) < min_gap:
            continue

        c = bars[i].c
        dist = c - hma[i]
        bull_band = (dist > atr_band * a) and (dist < max_ext * a)
        bear_band = (-dist > atr_band * a) and (-dist < max_ext * a)

        bull_fish = fish[i] > fish_min and (not req_slope or fish[i] > fish[i - 1])
        bear_fish = fish[i] < -fish_min and (not req_slope or fish[i] < fish[i - 1])

        bull_macro = (not use_ema) or (c > ema100[i] and ema100[i] >= ema100[i - 1] - 0.05 * a)
        bear_macro = (not use_ema) or (c < ema100[i] and ema100[i] <= ema100[i - 1] + 0.05 * a)

        if state <= 0 and bull_band and hma[i] > hma[i - 1] and bull_fish and bull_macro:
            state = 1
            sig[i] = 1
            last_i = i
        elif state >= 0 and bear_band and hma[i] < hma[i - 1] and bear_fish and bear_macro:
            state = -1
            sig[i] = -1
            last_i = i
    return sig


def eval_pre(pre_map, params, is_only=True):
    rr_pfs, rr_rets, rr_dds, fl_pfs, fl_rets, fl_dds, tr_rr, tr_fl = [], [], [], [], [], [], 0, 0
    per_asset = {}
    for sym, pre in pre_map.items():
        bars = pre['bars']
        av = pre['av']
        sig = signals_from_pre(pre, **params)
        split = int(len(bars) * 0.60)
        s_i, e_i = (0, split) if is_only else (split, len(bars))
        rr = sim_fixed_rr(bars, av, sig, s_i, e_i)
        fl = sim_flip(bars, sig, s_i, e_i)
        rr_pfs.append(rr['pf'])
        rr_rets.append(rr['total_ret'])
        rr_dds.append(rr['max_dd'])
        fl_pfs.append(fl['pf'])
        fl_rets.append(fl['total_ret'])
        fl_dds.append(fl['max_dd'])
        tr_rr += rr['trades']
        tr_fl += fl['trades']
        per_asset[sym] = {'rr': rr, 'flip': fl}
    return {
        'rr_pf': round(sum(rr_pfs) / 4, 3),
        'rr_ret': round(sum(rr_rets) / 4, 2),
        'rr_dd': round(sum(rr_dds) / 4, 2),
        'fl_pf': round(sum(fl_pfs) / 4, 3),
        'fl_ret': round(sum(fl_rets) / 4, 2),
        'fl_dd': round(sum(fl_dds) / 4, 2),
        'tr_rr': tr_rr,
        'tr_fl': tr_fl,
        'per_asset': per_asset,
    }


def main():
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}
    pre_map = {sym: precompute_asset(bars) for sym, bars in datasets.items()}

    v1_params = {'hma_len': 34, 'ent_win': 20, 'ent_max': 0.92, 'atr_band': 0.4, 'er_len': 14, 'fish_min': 0.0, 'min_gap': 6}
    v1_oos = eval_params(datasets, atrs, v1_params, is_only=False)

    candidates = []
    for hma_len in [21, 34]:
        for ent_max in [0.85, 0.89]:
            for atr_band in [0.25, 0.40]:
                for max_ext in [1.8, 2.5]:
                    for fish_min in [0.10, 0.25]:
                        for use_ema in [True, False]:
                            for req_slope in [True, False]:
                                p = {
                                    'hma_len': hma_len,
                                    'ent_max': ent_max,
                                    'atr_band': atr_band,
                                    'max_ext': max_ext,
                                    'fish_min': fish_min,
                                    'use_ema': use_ema,
                                    'req_slope': req_slope,
                                    'min_gap': 8,
                                }
                                m_is = eval_pre(pre_map, p, is_only=True)
                                if m_is['tr_rr'] >= 150 and m_is['tr_fl'] >= 110:
                                    score = (m_is['rr_pf'] * 1.4 + m_is['fl_pf']) - 0.005 * m_is['rr_dd']
                                    candidates.append((score, p, m_is))

    candidates.sort(key=lambda x: x[0], reverse=True)
    _, best_p, best_is = candidates[0]
    best_oos = eval_pre(pre_map, best_p, is_only=False)

    print('=== SS v1 (Current) OOS ===')
    print({k: v for k, v in v1_oos.items() if k != 'per_asset'})
    print('=== SS v2 (IS-Tuned) ===')
    print('Params:', best_p)
    print('  IS  :', {k: v for k, v in best_is.items() if k != 'per_asset'})
    print('  OOS :', {k: v for k, v in best_oos.items() if k != 'per_asset'})
    for sym, v in best_oos['per_asset'].items():
        print(f"    {sym} OOS | 2R: PF={v['rr']['pf']:.2f}, WR={v['rr']['win_rate']}%, Ret={v['rr']['total_ret']:+.1f}%, DD={v['rr']['max_dd']}%, Tr={v['rr']['trades']} | Flip: PF={v['flip']['pf']:.2f}, Ret={v['flip']['total_ret']:+.1f}%, Tr={v['flip']['trades']}")

    with (OUT_DIR / 'ss_v2_validation.json').open('w') as f:
        json.dump({'v1_oos': v1_oos, 'v2_params': best_p, 'v2_is': best_is, 'v2_oos': best_oos}, f, indent=2)


if __name__ == '__main__':
    main()
