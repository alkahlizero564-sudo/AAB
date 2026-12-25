#!/usr/bin/env python3
"""Test 5 Green/Red dual-moving-line crossover equations built from HH, FR, and EPRO."""
import json
import math
from PIL import Image, ImageDraw

from test_equations import SYMBOLS, load_bars, atr_series, sim_fixed_rr, sim_flip
from hh_fr_epro_lab import (
    build_epro,
    build_fr,
    build_hh,
    line_l1_consensus_gravity,
    line_l2_efficiency_fusion,
    line_l3_kalman_trisensor,
)
from render_visual_styles import OUT_DIR, draw_candles, base_canvas


def supersmoother(vals, period):
    n = len(vals)
    a1 = math.exp(-1.414 * math.pi / period)
    b1 = 2.0 * a1 * math.cos(1.414 * math.pi / period)
    c2, c3 = b1, -(a1 * a1)
    c1 = 1.0 - c2 - c3
    out = [math.nan] * n
    for i in range(2, n):
        if not math.isfinite(vals[i]):
            continue
        if not (math.isfinite(out[i - 1]) and math.isfinite(out[i - 2])):
            out[i] = vals[i]
        else:
            r_prev = vals[i - 1] if math.isfinite(vals[i - 1]) else vals[i]
            out[i] = c1 * 0.5 * (vals[i] + r_prev) + c2 * out[i - 1] + c3 * out[i - 2]
    return out


def median_spring_raw(hh, fr, epro, av, spring_k=0.45):
    n = len(hh)
    raw = [math.nan] * n
    for i in range(n):
        if not (math.isfinite(hh[i]) and math.isfinite(fr[i]) and math.isfinite(epro[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        med = sorted([hh[i], fr[i], epro[i]])[1]
        d1 = fr[i] - epro[i]
        d2 = hh[i] - epro[i]
        spring = ((1.0 if d1 > 0 else -1.0) * min(abs(d1), abs(d2)) * spring_k) if (d1 * d2 > 0) else 0.0
        raw[i] = med + spring
    return raw


def blend_raw(a_s, b_s, wa, wb):
    return [
        (wa * a + wb * b) if (math.isfinite(a) and math.isfinite(b)) else math.nan
        for a, b in zip(a_s, b_s)
    ]


def dual_d1(bars, hh, fr, er_fr, epro, er_ep, av):
    raw_fast = median_spring_raw(hh, fr, epro, av, 0.45)
    raw_slow = median_spring_raw(hh, fr, epro, av, 0.0)
    return supersmoother(raw_fast, 6.0), supersmoother(raw_slow, 18.0)


def dual_d2(bars, hh, fr, er_fr, epro, er_ep, av):
    fast = supersmoother(blend_raw(fr, hh, 0.60, 0.40), 6.0)
    slow = supersmoother(blend_raw(epro, hh, 0.70, 0.30), 14.0)
    return fast, slow


def dual_d3(bars, hh, fr, er_fr, epro, er_ep, av):
    fast = line_l2_efficiency_fusion(bars, hh, fr, er_fr, epro, er_ep, av)
    slow = line_l1_consensus_gravity(bars, hh, fr, epro, av)
    return fast, slow


def dual_d4(bars, hh, fr, er_fr, epro, er_ep, av):
    raw = median_spring_raw(hh, fr, epro, av, 0.45)
    return supersmoother(raw, 8.0), supersmoother(raw, 20.0)


def dual_d5(bars, hh, fr, er_fr, epro, er_ep, av):
    fast = line_l3_kalman_trisensor(bars, hh, fr, epro, av)
    slow = supersmoother(blend_raw(epro, hh, 0.65, 0.35), 14.0)
    return fast, slow


def crossover_signals(fast, slow, av, hyst=0.05):
    n = len(fast)
    sig = [0] * n
    state = 0
    for i in range(45, n):
        if not (math.isfinite(fast[i]) and math.isfinite(slow[i]) and math.isfinite(av[i]) and av[i] > 0):
            continue
        band = hyst * av[i]
        if state <= 0 and fast[i] > slow[i] + band:
            state = 1
            sig[i] = 1
        elif state >= 0 and fast[i] < slow[i] - band:
            state = -1
            sig[i] = -1
    return sig


def main():
    datasets = {sym: load_bars(sym) for sym in SYMBOLS}
    atrs = {sym: atr_series(bars, 14) for sym, bars in datasets.items()}
    base = {}
    for sym, bars in datasets.items():
        epro, er_ep, _ = build_epro(bars)
        fr, er_fr, _ = build_fr(bars)
        hh = build_hh(bars)
        base[sym] = (hh, fr, er_fr, epro, er_ep)

    duals = [
        ('D1_MedianSpring_FastSlow', dual_d1),
        ('D2_FR_HH_vs_EPRO_HH', dual_d2),
        ('D3_Efficiency_vs_Consensus', dual_d3),
        ('D4_MedianSpring_8_vs_20', dual_d4),
        ('D5_Kalman_vs_EPRO_SS', dual_d5),
    ]

    summary = []
    for did, fn in duals:
        is_rr, oos_rr, is_fl, oos_fl = [], [], [], []
        per_asset = {}
        for sym in SYMBOLS:
            bars = datasets[sym]
            av = atrs[sym]
            hh, fr, er_fr, epro, er_ep = base[sym]
            fast, slow = fn(bars, hh, fr, er_fr, epro, er_ep, av)
            sig = crossover_signals(fast, slow, av, hyst=0.05)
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

        summary.append({
            'id': did,
            'is_rr': avg(is_rr),
            'oos_rr': avg(oos_rr),
            'is_fl': avg(is_fl),
            'oos_fl': avg(oos_fl),
            'per_asset': per_asset,
        })

    summary.sort(key=lambda r: r['oos_rr']['pf'] + r['oos_fl']['pf'], reverse=True)
    with (OUT_DIR / 'dual_line_summary.json').open('w') as f:
        json.dump(summary, f, indent=2)

    print(f"{'Dual-Line Pair':<28} | {'IS-2R PF':>8} {'OOS-2R PF':>9} {'Ret%':>7} {'Tr':>4} | {'IS-Flip PF':>10} {'OOS-Flip PF':>11} {'Ret%':>7} {'Tr':>4}")
    print('-' * 102)
    for r in summary:
        print(f"{r['id']:<28} | {r['is_rr']['pf']:>8.3f} {r['oos_rr']['pf']:>9.3f} {r['oos_rr']['ret']:>7.1f} {r['oos_rr']['tr']:>4d} | {r['is_fl']['pf']:>10.3f} {r['oos_fl']['pf']:>11.3f} {r['oos_fl']['ret']:>7.1f} {r['oos_fl']['tr']:>4d}")

    # Render Green & Red dual-line preview for top pair on BTCUSDT 4h
    top_id = summary[0]['id']
    top_fn = dict(duals)[top_id]
    bars = datasets['BTCUSDT']
    av = atrs['BTCUSDT']
    hh, fr, er_fr, epro, er_ep = base['BTCUSDT']
    fast, slow = top_fn(bars, hh, fr, er_fr, epro, er_ep, av)
    sig = crossover_signals(fast, slow, av, hyst=0.05)

    start, end = len(bars) - 180, len(bars)
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1280, 680,
        f'Dual Moving Lines ({top_id}): BTCUSDT 4h (OOS)',
        'Green (Fast) crosses above Red (Slow) = BUY | Green crosses below Red = SELL',
        bars, start, end, lo, hi
    )

    # Subtle cloud fill between Green and Red lines
    for i in range(start + 1, end):
        if all(math.isfinite(x) for x in [fast[i], fast[i - 1], slow[i], slow[i - 1]]):
            rgb = (16, 225, 160) if fast[i] >= slow[i] else (244, 63, 94)
            odraw.polygon([
                (px(i - 1), py(fast[i - 1])),
                (px(i), py(fast[i])),
                (px(i), py(slow[i])),
                (px(i - 1), py(slow[i - 1])),
            ], fill=(*rgb, 28))

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    # Draw Red (Slow) and Green (Fast) lines
    for i in range(start + 1, end):
        if math.isfinite(slow[i]) and math.isfinite(slow[i - 1]):
            draw.line([(px(i - 1), py(slow[i - 1])), (px(i), py(slow[i]))], fill=(244, 63, 94, 240), width=2)
        if math.isfinite(fast[i]) and math.isfinite(fast[i - 1]):
            draw.line([(px(i - 1), py(fast[i - 1])), (px(i), py(fast[i]))], fill=(16, 230, 165, 255), width=3)

    # Draw crossover markers
    for i in range(start, end):
        if sig[i] == 0:
            continue
        x = px(i)
        y = py(fast[i])
        col = (16, 230, 165, 255) if sig[i] == 1 else (244, 63, 94, 255)
        draw.ellipse([x - 6, y - 6, x + 6, y + 6], fill=col, outline=(255, 255, 255, 230), width=2)

    img.convert('RGB').save(OUT_DIR / 'dual_line_top_preview.png')


if __name__ == '__main__':
    main()
