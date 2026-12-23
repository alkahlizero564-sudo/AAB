#!/usr/bin/env python3
"""Test & render ultra-clean BUY/SELL-only signals (zero clutter, strict alternation)."""
import math
from pathlib import Path
from PIL import Image, ImageDraw

from test_equations import (
    SYMBOLS,
    load_bars,
    atr_series,
    hma_series,
    ema_series,
    sim_fixed_rr,
    sim_flip,
)
from render_visual_styles import OUT_DIR, load_font, draw_candles, base_canvas


def clean_entropy_fisher_signals(bars, ent_max=0.87, min_gap=6):
    """Strictly alternating BUY (+1) / SELL (-1) signals combining Entropy + Fisher + Hull."""
    n = len(bars)
    sig = [0] * n
    if n < 110:
        return sig

    av = atr_series(bars, 14)
    hma = hma_series([b.c for b in bars], 21)
    vol_ema = ema_series([b.v for b in bars], 20)
    ema100 = ema_series([b.c for b in bars], 100)

    # Fisher Fractal Flow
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

    w_ent = 20
    state = 0
    last_i = -999

    for i in range(105, n):
        if not (
            math.isfinite(av[i]) and av[i] > 0
            and math.isfinite(hma[i]) and math.isfinite(hma[i - 1])
            and math.isfinite(fish[i]) and math.isfinite(trig[i])
            and math.isfinite(fish[i - 1]) and math.isfinite(trig[i - 1])
            and math.isfinite(ema100[i])
        ):
            continue
        if i - last_i < min_gap:
            continue

        # Shannon directional entropy
        counts = [0, 0, 0]
        for k in range(i - w_ent + 1, i + 1):
            r = (bars[k].c - bars[k - 1].c) / av[k] if (math.isfinite(av[k]) and av[k] > 0) else 0.0
            if r > 0.25: counts[2] += 1
            elif r < -0.25: counts[0] += 1
            else: counts[1] += 1
        ent = sum(-(c / w_ent) * math.log(c / w_ent) for c in counts if c > 0) / math.log(3.0)

        if ent > ent_max:
            continue

        bull_cross = fish[i - 1] <= trig[i - 1] and fish[i] > trig[i] and fish[i] < 0.85
        bear_cross = fish[i - 1] >= trig[i - 1] and fish[i] < trig[i] and fish[i] > -0.85
        hull_bull = bars[i].c > hma[i] + 0.15 * av[i] and hma[i] > hma[i - 1]
        hull_bear = bars[i].c < hma[i] - 0.15 * av[i] and hma[i] < hma[i - 1]

        if state <= 0 and (bull_cross or hull_bull) and bars[i].c > ema100[i] and fish[i] > -0.3:
            state = 1
            sig[i] = 1
            last_i = i
        elif state >= 0 and (bear_cross or hull_bear) and bars[i].c < ema100[i] and fish[i] < 0.3:
            state = -1
            sig[i] = -1
            last_i = i

    return sig


def run_backtest():
    print("Clean Alternating Entropy+Fisher (OOS 40% across 4 assets):")
    rr_pfs, rr_rets, fl_pfs, fl_rets, tr_counts = [], [], [], [], []
    for sym in SYMBOLS:
        bars = load_bars(sym)
        av = atr_series(bars, 14)
        sig = clean_entropy_fisher_signals(bars)
        split = int(len(bars) * 0.60)
        orr = sim_fixed_rr(bars, av, sig, split, len(bars))
        ofl = sim_flip(bars, sig, split, len(bars))
        rr_pfs.append(orr['pf'])
        rr_rets.append(orr['total_ret'])
        fl_pfs.append(ofl['pf'])
        fl_rets.append(ofl['total_ret'])
        tr_counts.append(ofl['trades'])
        print(f"  {sym}: 2R PF={orr['pf']:.2f} (WR={orr['win_rate']:.1f}%, Ret={orr['total_ret']:+.1f}%, Tr={orr['trades']}) | Flip PF={ofl['pf']:.2f} (Ret={ofl['total_ret']:+.1f}%, Tr={ofl['trades']})")
    print(f"  AVG : 2R PF={sum(rr_pfs)/4:.3f} (Ret={sum(rr_rets)/4:+.1f}%) | Flip PF={sum(fl_pfs)/4:.3f} (Ret={sum(fl_rets)/4:+.1f}%, Total Flip Tr={sum(tr_counts)})")


def render_clean_variant(bars, sig, start, end, variant: str):
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    titles = {
        'pills': ('Clean 1: Pill Badges (BUY / SELL Only)', 'Zero lines or bands | Strictly alternating high-contrast BUY / SELL pills'),
        'arrows': ('Clean 2: Minimalist Arrows (No Text)', 'Zero lines or text | Crisp glowing directional chevrons only'),
        'dot_tag': ('Clean 3: Anchor Dot + Micro Tag (B / S)', 'Zero lines | Tiny anchor dot on candle tip + minimal B / S tag'),
    }
    t, sub = titles[variant]
    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680, t, sub, bars, start, end, lo, hi
    )

    draw_candles(draw, bars, start, end, px, py, plot_w)
    f_pill = load_font(11, True)
    f_micro = load_font(10, True)

    for i in range(start, end):
        s = sig[i]
        if s == 0:
            continue
        x = px(i)
        is_buy = (s == 1)
        col = (16, 215, 150, 255) if is_buy else (244, 63, 94, 255)
        glow = (16, 215, 150, 70) if is_buy else (244, 63, 94, 70)

        if variant == 'pills':
            y = py(bars[i].l) + 20 if is_buy else py(bars[i].h) - 20
            stem_y = py(bars[i].l) + 4 if is_buy else py(bars[i].h) - 4
            draw.line([(x, stem_y), (x, y)], fill=col, width=2)
            lbl = 'BUY' if is_buy else 'SELL'
            w_box = 20 if is_buy else 23
            odraw.rounded_rectangle([x - w_box - 3, y - 12, x + w_box + 3, y + 12], radius=6, fill=glow)
            draw.rounded_rectangle([x - w_box, y - 10, x + w_box, y + 10], radius=5, fill=col)
            draw.text((x - (12 if is_buy else 14), y - 7), lbl, fill=(10, 14, 22, 255), font=f_pill)

        elif variant == 'arrows':
            y = py(bars[i].l) + 16 if is_buy else py(bars[i].h) - 16
            odraw.ellipse([x - 13, y - 13, x + 13, y + 13], fill=glow)
            if is_buy:
                draw.polygon([(x, y - 8), (x - 8, y + 6), (x + 8, y + 6)], fill=col)
            else:
                draw.polygon([(x, y + 8), (x - 8, y - 6), (x + 8, y - 6)], fill=col)

        elif variant == 'dot_tag':
            y_dot = py(bars[i].l) + 7 if is_buy else py(bars[i].h) - 7
            y_lbl = y_dot + (14 if is_buy else -14)
            draw.ellipse([x - 3, y_dot - 3, x + 3, y_dot + 3], fill=col)
            lbl = 'B' if is_buy else 'S'
            draw.rounded_rectangle([x - 9, y_lbl - 8, x + 9, y_lbl + 8], radius=4, fill=(17, 24, 39, 230), outline=col, width=1)
            draw.text((x - 4, y_lbl - 6), lbl, fill=col, font=f_micro)

    img = Image.alpha_composite(img, ov)
    out = OUT_DIR / f'clean_{variant}.png'
    img.convert('RGB').save(out)
    return out


def main():
    from test_equations import eq7_entropy_hull, eq8_fisher_fractal
    bars = load_bars('BTCUSDT')
    sig = eq7_entropy_hull(bars)
    start, end = len(bars) - 220, len(bars)

    paths = [
        render_clean_variant(bars, sig, start, end, 'pills'),
        render_clean_variant(bars, sig, start, end, 'arrows'),
        render_clean_variant(bars, sig, start, end, 'dot_tag'),
    ]

    imgs = [Image.open(p).resize((900, 510), Image.Resampling.LANCZOS) for p in paths]
    grid = Image.new('RGB', (1820, 1040), (8, 11, 17))
    grid.paste(imgs[0], (10, 10))
    grid.paste(imgs[1], (910, 10))
    grid.paste(imgs[2], (460, 525))
    grid.save(OUT_DIR / 'clean_signals_3up.png')
    print('Saved clean BUY/SELL previews in', OUT_DIR)


if __name__ == '__main__':
    main()
