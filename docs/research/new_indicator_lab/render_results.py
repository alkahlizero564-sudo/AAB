#!/usr/bin/env python3
"""Render comparison chart and a new visual-style preview on BTCUSDT 4h."""
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

from test_equations import (
    load_bars,
    atr_series,
    hma_series,
    ema_series,
    eq7_entropy_hull,
    eq8_fisher_fractal,
)

OUT_DIR = Path(__file__).resolve().parent / 'results'


def load_font(size: int):
    for p in [
        '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    ]:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def render_comparison(summary: list):
    w, h = 1280, 720
    img = Image.new('RGB', (w, h), (13, 17, 23))
    draw = ImageDraw.Draw(img)
    f_title = load_font(24)
    f_sub = load_font(14)
    f_lbl = load_font(13)

    draw.text((40, 26), 'New Indicator Lab: 8 Equations OOS Comparison (BTC, ETH, SOL, BNB 4h)', fill=(240, 246, 252), font=f_title)
    draw.text((40, 58), 'Out-of-Sample (last 40% of 2021-2026) | Next-bar open | 10 bps round-trip cost', fill=(139, 148, 158), font=f_sub)

    # Legend
    draw.rectangle([900, 32, 916, 48], fill=(46, 160, 67))
    draw.text((924, 31), 'OOS Flip PF', fill=(201, 209, 217), font=f_lbl)
    draw.rectangle([1040, 32, 1056, 48], fill=(56, 139, 253))
    draw.text((1064, 31), 'OOS Fixed-2R PF', fill=(201, 209, 217), font=f_lbl)

    left = 260
    right = 1220
    top = 110
    row_h = 70
    max_pf = 2.0

    # Baseline PF = 1.0
    x_one = left + int((1.0 / max_pf) * (right - left))
    draw.line([(x_one, top - 10), (x_one, top + len(summary) * row_h - 10)], fill=(248, 81, 73), width=2)
    draw.text((x_one - 28, top - 28), 'PF = 1.0', fill=(248, 81, 73), font=f_lbl)

    for idx, r in enumerate(summary):
        y = top + idx * row_h
        pf_fl = min(max_pf, r['oos_flip']['pf'])
        pf_rr = min(max_pf, r['oos_rr']['pf'])
        ret_fl = r['oos_flip']['total_ret']
        ret_rr = r['oos_rr']['total_ret']

        draw.text((40, y + 6), r['id'], fill=(240, 246, 252), font=f_lbl)
        draw.text((40, y + 26), r['name'][:30], fill=(139, 148, 158), font=f_lbl)

        # Flip bar
        x_fl = left + int((pf_fl / max_pf) * (right - left))
        c_fl = (46, 160, 67) if pf_fl >= 1.0 else (110, 118, 129)
        draw.rectangle([left, y + 6, max(left + 2, x_fl), y + 24], fill=c_fl)
        draw.text((x_fl + 8, y + 6), f"{r['oos_flip']['pf']:.2f} ({ret_fl:+.1f}%)", fill=(201, 209, 217), font=f_lbl)

        # RR bar
        x_rr = left + int((pf_rr / max_pf) * (right - left))
        c_rr = (56, 139, 253) if pf_rr >= 1.0 else (88, 96, 105)
        draw.rectangle([left, y + 30, max(left + 2, x_rr), y + 48], fill=c_rr)
        draw.text((x_rr + 8, y + 30), f"{r['oos_rr']['pf']:.2f} ({ret_rr:+.1f}%)", fill=(201, 209, 217), font=f_lbl)

        draw.line([(40, y + row_h - 6), (right, y + row_h - 6)], fill=(33, 38, 45), width=1)

    img.save(OUT_DIR / 'equations_comparison.png')


def render_visual_preview():
    """Render a new visual style prototype: Spectral Entropy Aura Channel + Fisher Pulse."""
    bars = load_bars('BTCUSDT')
    av = atr_series(bars, 14)
    hma = hma_series([b.c for b in bars], 21)
    sig7 = eq7_entropy_hull(bars)
    sig8 = eq8_fisher_fractal(bars)

    # Compute entropy for aura width/opacity
    w_ent = 20
    ent_list = [1.0] * len(bars)
    for i in range(45, len(bars)):
        counts = [0, 0, 0]
        for k in range(i - w_ent + 1, i + 1):
            r = (bars[k].c - bars[k - 1].c) / av[k] if (math.isfinite(av[k]) and av[k] > 0) else 0.0
            if r > 0.25: counts[2] += 1
            elif r < -0.25: counts[0] += 1
            else: counts[1] += 1
        ent = sum(-(c / w_ent) * math.log(c / w_ent) for c in counts if c > 0)
        ent_list[i] = ent / math.log(3.0)

    # Pick last 160 bars of OOS
    start = len(bars) - 160
    end = len(bars)
    view = bars[start:end]

    w, h = 1400, 780
    img = Image.new('RGBA', (w, h), (10, 14, 22, 255))
    overlay = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    odraw = ImageDraw.Draw(overlay)

    f_title = load_font(22)
    f_sub = load_font(13)

    pad_l, pad_r, pad_t, pad_b = 50, 90, 80, 50
    plot_w = w - pad_l - pad_r
    plot_h = h - pad_t - pad_b

    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008
    for i in range(start, end):
        if math.isfinite(hma[i]) and math.isfinite(av[i]):
            lo = min(lo, hma[i] - 1.5 * av[i])
            hi = max(hi, hma[i] + 1.5 * av[i])

    def px(idx):
        return pad_l + int((idx - start + 0.5) * plot_w / len(view))

    def py(price):
        return pad_t + int((hi - price) / (hi - lo) * plot_h)

    # Grid
    for g in range(5):
        gy = pad_t + int(g * plot_h / 4)
        p_val = hi - g * (hi - lo) / 4
        draw.line([(pad_l, gy), (w - pad_r, gy)], fill=(25, 32, 46, 255), width=1)
        draw.text((w - pad_r + 8, gy - 7), f'{p_val:,.0f}', fill=(120, 132, 150, 255), font=f_sub)

    # New Visual Style: Multi-layer Spectral Entropy Aura Ribbon
    for i in range(start + 1, end):
        if not (math.isfinite(hma[i]) and math.isfinite(hma[i - 1]) and math.isfinite(av[i]) and math.isfinite(av[i - 1])):
            continue
        x0, x1 = px(i - 1), px(i)
        bull = hma[i] >= hma[i - 1]
        order = max(0.0, min(1.0, (1.0 - ent_list[i]) * 2.5))  # 0=chop, 1=ordered trend
        base_rgb = (0, 230, 180) if bull else (255, 75, 110)

        # Outer & inner translucent aura bands
        for mult, alpha_scale in [(1.35, 35), (0.75, 65)]:
            a = int(alpha_scale * (0.35 + 0.65 * order))
            poly = [
                (x0, py(hma[i - 1] + mult * av[i - 1])),
                (x1, py(hma[i] + mult * av[i])),
                (x1, py(hma[i] - mult * av[i])),
                (x0, py(hma[i - 1] - mult * av[i - 1])),
            ]
            odraw.polygon(poly, fill=(*base_rgb, a))

    img = Image.alpha_composite(img, overlay)
    draw = ImageDraw.Draw(img)

    # Candles
    cw = max(2, int(plot_w / len(view) * 0.6))
    for i in range(start, end):
        b = bars[i]
        x = px(i)
        bull = b.c >= b.o
        col = (38, 166, 154, 255) if bull else (239, 83, 80, 255)
        draw.line([(x, py(b.h)), (x, py(b.l))], fill=col, width=1)
        y_top, y_bot = min(py(b.o), py(b.c)), max(py(b.o), py(b.c))
        if y_bot == y_top:
            y_bot += 1
        draw.rectangle([x - cw // 2, y_top, x + cw // 2, y_bot], fill=col)

    # Glowing Core Line (HMA)
    for i in range(start + 1, end):
        if math.isfinite(hma[i]) and math.isfinite(hma[i - 1]):
            bull = hma[i] >= hma[i - 1]
            col = (0, 255, 200, 255) if bull else (255, 90, 130, 255)
            draw.line([(px(i - 1), py(hma[i - 1])), (px(i), py(hma[i]))], fill=col, width=3)

    # Pulse Halos for EQ7 / EQ8 signals
    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0:
            x = px(i)
            y = py(bars[i].l) + 14 if s == 1 else py(bars[i].h) - 14
            col = (0, 255, 190, 255) if s == 1 else (255, 85, 125, 255)
            draw.ellipse([x - 8, y - 8, x + 8, y + 8], outline=col, width=2)
            draw.ellipse([x - 4, y - 4, x + 4, y + 4], fill=col)

    draw.text((50, 22), 'Visual Style Prototype: Entropy-Modulated Spectral Aura + Pulse Halos (BTCUSDT 4h)', fill=(240, 246, 252, 255), font=f_title)
    draw.text((50, 50), 'Ribbon width & glow intensity adapt to Shannon Directional Entropy | Halos = EQ7 / EQ8 Triggers', fill=(139, 148, 158, 255), font=f_sub)

    img.convert('RGB').save(OUT_DIR / 'top_equation_visual_preview.png')


if __name__ == '__main__':
    with (OUT_DIR / 'equations_summary.json').open() as f:
        summary = json.load(f)
    render_comparison(summary)
    render_visual_preview()
    print('Saved charts to', OUT_DIR)
