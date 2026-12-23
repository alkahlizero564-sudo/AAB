#!/usr/bin/env python3
"""In-Sample tuning & Out-of-Sample validation for the final Clean-Arrow indicator."""
import json
import math
from pathlib import Path

from test_equations import (
    SYMBOLS,
    load_bars,
    atr_series,
    hma_series,
    ema_series,
    sim_fixed_rr,
    sim_flip,
)
from render_visual_styles import OUT_DIR, draw_candles, base_canvas
from PIL import Image


def build_final_signals(
    bars,
    hma_len=21,
    ent_win=20,
    ent_max=0.88,
    atr_band=0.25,
    er_len=14,
    fish_min=0.0,
    min_gap=6,
):
    """Entropy-Gated Hull + Fisher Confirmation (causal, zero lookahead)."""
    n = len(bars)
    sig = [0] * n
    if n < max(hma_len, ent_win, er_len) + 30:
        return sig

    closes = [b.c for b in bars]
    hma = hma_series(closes, hma_len)
    av = atr_series(bars, 14)
    vol_ema = ema_series([b.v for b in bars], 20)

    # Fisher Fractal Flow
    raw = [0.0] * n
    for i in range(er_len + 1, n):
        net = bars[i].c - bars[i - er_len].c
        tot = sum(abs(bars[k].c - bars[k - 1].c) for k in range(i - er_len + 1, i + 1))
        er_signed = (net / tot) if tot > 0 else 0.0
        vr = (bars[i].v / vol_ema[i]) if (math.isfinite(vol_ema[i]) and vol_ema[i] > 0) else 1.0
        vol_boost = math.tanh(0.6 * vr)
        x = max(-0.96, min(0.96, er_signed * (0.65 + 0.35 * vol_boost)))
        raw[i] = 0.5 * math.log((1.0 + x) / (1.0 - x))
    fish = ema_series(raw, 4)

    state = 0
    last_i = -999
    start_i = max(45, hma_len + 10, ent_win + 5, er_len + 10)

    for i in range(start_i, n):
        if not (
            math.isfinite(hma[i]) and math.isfinite(hma[i - 1])
            and math.isfinite(av[i]) and av[i] > 0
            and math.isfinite(fish[i])
        ):
            continue

        # Shannon directional entropy over ent_win
        counts = [0, 0, 0]
        for k in range(i - ent_win + 1, i + 1):
            r = (bars[k].c - bars[k - 1].c) / av[k] if (math.isfinite(av[k]) and av[k] > 0) else 0.0
            if r > 0.25:
                counts[2] += 1
            elif r < -0.25:
                counts[0] += 1
            else:
                counts[1] += 1
        ent = sum(-(c / ent_win) * math.log(c / ent_win) for c in counts if c > 0) / math.log(3.0)

        if ent > ent_max or (i - last_i) < min_gap:
            continue

        if state <= 0 and bars[i].c > hma[i] + atr_band * av[i] and hma[i] > hma[i - 1] and fish[i] > fish_min:
            state = 1
            sig[i] = 1
            last_i = i
        elif state >= 0 and bars[i].c < hma[i] - atr_band * av[i] and hma[i] < hma[i - 1] and fish[i] < -fish_min:
            state = -1
            sig[i] = -1
            last_i = i

    return sig


def eval_params(datasets, atrs, params, is_only=True):
    rr_pfs, rr_rets, fl_pfs, fl_rets, tr_rr, tr_fl = [], [], [], [], 0, 0
    per_asset = {}
    for sym, bars in datasets.items():
        av = atrs[sym]
        sig = build_final_signals(bars, **params)
        split = int(len(bars) * 0.60)
        s_i, e_i = (0, split) if is_only else (split, len(bars))
        rr = sim_fixed_rr(bars, av, sig, s_i, e_i)
        fl = sim_flip(bars, sig, s_i, e_i)
        rr_pfs.append(rr['pf'])
        rr_rets.append(rr['total_ret'])
        fl_pfs.append(fl['pf'])
        fl_rets.append(fl['total_ret'])
        tr_rr += rr['trades']
        tr_fl += fl['trades']
        per_asset[sym] = {'rr': rr, 'flip': fl}
    return {
        'rr_pf': round(sum(rr_pfs) / 4, 3),
        'rr_ret': round(sum(rr_rets) / 4, 2),
        'fl_pf': round(sum(fl_pfs) / 4, 3),
        'fl_ret': round(sum(fl_rets) / 4, 2),
        'tr_rr': tr_rr,
        'tr_fl': tr_fl,
        'per_asset': per_asset,
    }


def render_clean2_preview(sym, bars, sig):
    start, end = len(bars) - 200, len(bars)
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1280, 680,
        f'Final Indicator Preview (Clean 2 Arrows): {sym} 4h (OOS)',
        'Entropy-Gated Hull + Fisher Confirmation | Minimalist Glowing Arrows Only',
        bars, start, end, lo, hi
    )
    draw_candles(draw, bars, start, end, px, py, plot_w)

    for i in range(start, end):
        s = sig[i]
        if s == 0:
            continue
        x = px(i)
        is_buy = (s == 1)
        col = (16, 215, 150, 255) if is_buy else (244, 63, 94, 255)
        glow = (16, 215, 150, 75) if is_buy else (244, 63, 94, 75)
        y = py(bars[i].l) + 16 if is_buy else py(bars[i].h) - 16
        odraw.ellipse([x - 13, y - 13, x + 13, y + 13], fill=glow)
        if is_buy:
            draw.polygon([(x, y - 8), (x - 8, y + 6), (x + 8, y + 6)], fill=col)
        else:
            draw.polygon([(x, y + 8), (x - 8, y - 6), (x + 8, y - 6)], fill=col)

    img = Image.alpha_composite(img, ov)
    out = OUT_DIR / f'final_clean2_{sym}.png'
    img.convert('RGB').save(out)
    return out


def main():
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}

    # Grid search strictly on In-Sample (first 60%)
    candidates = []
    for hma_len in [21, 34, 50]:
        for ent_max in [0.84, 0.88, 0.92]:
            for atr_band in [0.15, 0.25, 0.40]:
                for fish_min in [0.0, 0.10]:
                    p = {
                        'hma_len': hma_len,
                        'ent_win': 20,
                        'ent_max': ent_max,
                        'atr_band': atr_band,
                        'er_len': 14,
                        'fish_min': fish_min,
                        'min_gap': 6,
                    }
                    m_is = eval_params(datasets, atrs, p, is_only=True)
                    if m_is['tr_fl'] >= 200:
                        score = m_is['rr_pf'] + m_is['fl_pf']
                        candidates.append((score, p, m_is))

    candidates.sort(key=lambda x: x[0], reverse=True)
    best_score, best_p, best_is = candidates[0]
    best_oos = eval_params(datasets, atrs, best_p, is_only=False)

    print('Best In-Sample Params:', best_p)
    print('  IS  :', {k: v for k, v in best_is.items() if k != 'per_asset'})
    print('  OOS :', {k: v for k, v in best_oos.items() if k != 'per_asset'})
    for sym, v in best_oos['per_asset'].items():
        print(f"    {sym} OOS | 2R: PF={v['rr']['pf']:.2f}, WR={v['rr']['win_rate']}%, Ret={v['rr']['total_ret']:+.1f}%, Tr={v['rr']['trades']} | Flip: PF={v['flip']['pf']:.2f}, Ret={v['flip']['total_ret']:+.1f}%, Tr={v['flip']['trades']}")

    with (OUT_DIR / 'final_indicator_validation.json').open('w') as f:
        json.dump({'params': best_p, 'is': best_is, 'oos': best_oos}, f, indent=2)

    for sym in ['BTCUSDT', 'ETHUSDT']:
        sig = build_final_signals(datasets[sym], **best_p)
        render_clean2_preview(sym, datasets[sym], sig)


if __name__ == '__main__':
    main()
