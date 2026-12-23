#!/usr/bin/env python3
"""Render 4 radically different visual styles (no generic MA-line clones) for Entropy + Fisher."""
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

from test_equations import load_bars
from render_visual_styles import (
    OUT_DIR,
    load_font,
    compute_indicator_series,
    draw_candles,
    base_canvas,
)


def render_style_e(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style E: Quantum Stepped Shelves & Breakout Portals (No curved lines)."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style E: Stepped Equilibrium Shelves & Breakout Portals',
        'Zero curved lines | Dynamic horizontal value shelves + glassmorphic target zones',
        bars, start, end, lo, hi
    )

    # Build stepped shelf that only updates when Fisher crosses or price breaks 1.2*ATR from shelf
    shelf = [math.nan] * len(bars)
    cur = bars[start].c
    for i in range(start, end):
        a = av[i] if math.isfinite(av[i]) else (bars[i].h - bars[i].l)
        if sig7[i] != 0 or sig8[i] != 0 or abs(bars[i].c - cur) > 1.35 * a:
            cur = hma[i] if math.isfinite(hma[i]) else bars[i].c
        shelf[i] = cur

    # Draw translucent shelf zones (+/- 0.45 ATR around stepped shelf)
    step_w = max(2, int(plot_w / (end - start)))
    for i in range(start, end):
        a = av[i] if math.isfinite(av[i]) else 0.0
        s_val = shelf[i]
        if not math.isfinite(s_val) or a <= 0:
            continue
        bull = bars[i].c >= s_val
        rgb = (34, 211, 238) if bull else (251, 113, 133)
        x = px(i)
        y1, y2 = py(s_val + 0.40 * a), py(s_val - 0.40 * a)
        odraw.rectangle([x - step_w // 2, y1, x + step_w // 2 + 1, y2], fill=(*rgb, 36))

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    # Crisp stepped shelf line
    for i in range(start + 1, end):
        x0, x1 = px(i - 1), px(i)
        y0, y1 = py(shelf[i - 1]), py(shelf[i])
        bull = bars[i].c >= shelf[i]
        col = (34, 211, 238, 240) if bull else (251, 113, 133, 240)
        draw.line([(x0, y0), (x1, y0)], fill=col, width=2)
        if y1 != y0:
            draw.line([(x1, y0), (x1, y1)], fill=(255, 255, 255, 110), width=1)

    # Breakout portals (horizontal target bars extending 8 bars forward)
    for i in range(start, end - 2):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0 and math.isfinite(av[i]):
            x0 = px(i)
            x1 = px(min(end - 1, i + 7))
            tgt = bars[i].c + (3.0 * av[i] if s == 1 else -3.0 * av[i])
            col = (34, 211, 238, 255) if s == 1 else (251, 113, 133, 255)
            yt = py(tgt)
            draw.line([(x0, yt), (x1, yt)], fill=col, width=2)
            draw.ellipse([x0 - 4, py(bars[i].c) - 4, x0 + 4, py(bars[i].c) + 4], fill=col)

    out = OUT_DIR / 'style_e_stepped_shelves.png'
    img.convert('RGB').save(out)
    return out


def render_style_f(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style F: Seismic Impulse Equalizer + Concentric Shockwave Arcs."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style F: Seismic Impulse Equalizer + Shockwave Rings',
        'Vertical momentum equalizer bars anchored to price + concentric sonar rings on regime shifts',
        bars, start, end, lo, hi
    )

    # Draw seismic equalizer bars behind candles (centered on HMA, height = Fisher * ATR)
    bw = max(2, int(plot_w / (end - start) * 0.45))
    for i in range(start, end):
        if not (math.isfinite(hma[i]) and math.isfinite(av[i]) and math.isfinite(fish[i])):
            continue
        x = px(i)
        y_base = py(hma[i])
        y_tip = py(hma[i] + 0.85 * av[i] * fish[i])
        yt, yb = min(y_base, y_tip), max(y_base, y_tip)
        order = max(0.25, min(1.0, (0.95 - ent_list[i]) * 2.5))
        rgb = (16, 185, 129) if fish[i] >= 0 else (245, 158, 11)
        odraw.rectangle([x - bw // 2, yt, x + bw // 2, yb], fill=(*rgb, int(110 * order)))

    # Concentric shockwave rings at signals
    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0:
            x = px(i)
            y = py(bars[i].c)
            rgb = (16, 220, 150) if s == 1 else (245, 158, 11)
            for rad, alpha in [(10, 210), (20, 130), (32, 65)]:
                odraw.ellipse([x - rad, y - rad, x + rad, y + rad], outline=(*rgb, alpha), width=2)

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    out = OUT_DIR / 'style_f_seismic_sonar.png'
    img.convert('RGB').save(out)
    return out


def render_style_g(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style G: Ultra-Minimal Tactical HUD + Forward Probability Cone."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style G: Ultra-Minimal Tactical HUD + Probability Cone',
        'Zero line clutter | Crisp BUY/SELL tactical pills + forward volatility cone + live corner HUD',
        bars, start, end, lo, hi
    )

    draw_candles(draw, bars, start, end, px, py, plot_w)
    f_pill = load_font(10, True)
    f_hud = load_font(12, True)
    f_hud_s = load_font(11, False)

    # Forward probability cone from the last bar (or last signal)
    last_i = end - 15
    if math.isfinite(av[last_i]):
        x0 = px(last_i)
        y0 = py(bars[last_i].c)
        x_end = px(end - 1)
        drift = 0.15 * av[last_i] * (1 if (fish[last_i] if math.isfinite(fish[last_i]) else 0) >= 0 else -1)
        cone_h = 2.8 * av[last_i]
        cone_rgb = (56, 189, 248) if drift >= 0 else (244, 63, 94)
        odraw.polygon([
            (x0, y0),
            (x_end, py(bars[last_i].c + drift * 6 + cone_h)),
            (x_end, py(bars[last_i].c + drift * 6 - cone_h)),
        ], fill=(*cone_rgb, 42))
        odraw.line([(x0, y0), (x_end, py(bars[last_i].c + drift * 6 + cone_h))], fill=(*cone_rgb, 150), width=1)
        odraw.line([(x0, y0), (x_end, py(bars[last_i].c + drift * 6 - cone_h))], fill=(*cone_rgb, 150), width=1)
        odraw.line([(x0, y0), (x_end, py(bars[last_i].c + drift * 6))], fill=(255, 255, 255, 140), width=1)

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)

    # Crisp tactical pills (filtered so they don't overlap)
    last_sig_x = -999
    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0 and px(i) - last_sig_x > 34:
            last_sig_x = px(i)
            x = px(i)
            y = py(bars[i].l) + 18 if s == 1 else py(bars[i].h) - 18
            col = (16, 185, 129, 255) if s == 1 else (239, 68, 68, 255)
            lbl = 'BUY' if s == 1 else 'SELL'
            draw.rounded_rectangle([x - 18, y - 9, x + 18, y + 9], radius=4, fill=col)
            draw.text((x - 12, y - 6), lbl, fill=(10, 14, 22, 255), font=f_pill)

    # Sleek Corner HUD card (top-left inside chart)
    hx, hy = pad_l + 14, pad_t + 12
    draw.rounded_rectangle([hx, hy, hx + 235, hy + 84], radius=8, fill=(17, 24, 39, 225), outline=(56, 189, 248, 120), width=1)
    cur_ent = (1.0 - ent_list[-1]) * 100.0
    cur_fish = fish[-1] if math.isfinite(fish[-1]) else 0.0
    regime = 'ORDERED TREND' if ent_list[-1] < 0.88 else 'CHOP / NOISE'
    r_col = (52, 211, 153, 255) if ent_list[-1] < 0.88 else (251, 191, 36, 255)
    draw.text((hx + 12, hy + 10), f'REGIME: {regime}', fill=r_col, font=f_hud)
    draw.text((hx + 12, hy + 34), f'Order Clarity: {cur_ent:.1f}%', fill=(203, 213, 225, 255), font=f_hud_s)
    draw.text((hx + 12, hy + 54), f'Fisher Flow:   {cur_fish:+.2f}', fill=(203, 213, 225, 255), font=f_hud_s)

    out = OUT_DIR / 'style_g_tactical_hud.png'
    img.convert('RGB').save(out)
    return out


def render_style_h(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style H: Topographic Iso-Contour Heatfield (5 stepped elevation contours)."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.990
    hi = max(b.h for b in view) * 1.010
    for i in range(start, end):
        if math.isfinite(hma[i]) and math.isfinite(av[i]):
            lo = min(lo, hma[i] - 2.2 * av[i])
            hi = max(hi, hma[i] + 2.2 * av[i])

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style H: Topographic Iso-Contour Heatfield',
        '5-level topographic elevation field shifting from cool indigo (calm) to molten gold/crimson (impulse)',
        bars, start, end, lo, hi
    )

    # 5 concentric contour bands
    levels = [2.2, 1.65, 1.15, 0.70, 0.32]
    for lvl_idx, mult in enumerate(levels):
        for i in range(start + 1, end):
            if not (math.isfinite(hma[i]) and math.isfinite(hma[i - 1]) and math.isfinite(av[i]) and math.isfinite(av[i - 1])):
                continue
            f_abs = min(1.0, abs(fish[i]) / 1.5) if math.isfinite(fish[i]) else 0.0
            # Color gradient: cool indigo/cyan when calm, molten gold/crimson on impulse
            if fish[i] >= 0:
                r = int(20 + 235 * f_abs * (lvl_idx / 4.0))
                g = int(120 + 115 * (1.0 - 0.3 * f_abs))
                b_c = int(220 - 140 * f_abs)
            else:
                r = int(99 + 150 * f_abs)
                g = int(102 - 55 * f_abs)
                b_c = int(241 - 160 * f_abs)
            alpha = 18 + lvl_idx * 10
            odraw.polygon([
                (px(i - 1), py(hma[i - 1] + mult * av[i - 1])),
                (px(i), py(hma[i] + mult * av[i])),
                (px(i), py(hma[i] - mult * av[i])),
                (px(i - 1), py(hma[i - 1] - mult * av[i - 1])),
            ], fill=(r, g, b_c, alpha))
            # Subtle contour ridge line
            odraw.line([(px(i - 1), py(hma[i - 1] + mult * av[i - 1])), (px(i), py(hma[i] + mult * av[i]))], fill=(r, g, b_c, 75), width=1)
            odraw.line([(px(i - 1), py(hma[i - 1] - mult * av[i - 1])), (px(i), py(hma[i] - mult * av[i]))], fill=(r, g, b_c, 75), width=1)

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    out = OUT_DIR / 'style_h_topographic.png'
    img.convert('RGB').save(out)
    return out


def main():
    bars = load_bars('BTCUSDT')
    av, hma, ent_list, fish, trig, sig7, sig8 = compute_indicator_series(bars)
    start, end = len(bars) - 150, len(bars)

    paths = [
        render_style_e(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
        render_style_f(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
        render_style_g(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
        render_style_h(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
    ]

    imgs = [Image.open(p).resize((900, 520), Image.Resampling.LANCZOS) for p in paths]
    grid = Image.new('RGB', (1820, 1060), (8, 11, 17))
    grid.paste(imgs[0], (10, 10))
    grid.paste(imgs[1], (910, 10))
    grid.paste(imgs[2], (10, 530))
    grid.paste(imgs[3], (910, 530))
    grid.save(OUT_DIR / 'visual_styles_v2_4up.png')
    print('Generated v2 visual styles in', OUT_DIR)


if __name__ == '__main__':
    main()
