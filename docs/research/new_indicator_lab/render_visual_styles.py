#!/usr/bin/env python3
"""Render 4 distinct visual style prototypes for the Entropy + Fisher Fractal indicator."""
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


def load_font(size: int, bold: bool = False):
    paths = (
        ['/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']
        if bold else
        ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf']
    )
    for p in paths:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def compute_indicator_series(bars):
    n = len(bars)
    av = atr_series(bars, 14)
    hma = hma_series([b.c for b in bars], 21)
    vol_ema = ema_series([b.v for b in bars], 20)

    # Shannon directional entropy (0..1, lower = more ordered)
    w_ent = 20
    ent_list = [1.0] * n
    for i in range(45, n):
        counts = [0, 0, 0]
        for k in range(i - w_ent + 1, i + 1):
            r = (bars[k].c - bars[k - 1].c) / av[k] if (math.isfinite(av[k]) and av[k] > 0) else 0.0
            if r > 0.25: counts[2] += 1
            elif r < -0.25: counts[0] += 1
            else: counts[1] += 1
        ent = sum(-(c / w_ent) * math.log(c / w_ent) for c in counts if c > 0)
        ent_list[i] = ent / math.log(3.0)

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

    sig7 = eq7_entropy_hull(bars)
    sig8 = eq8_fisher_fractal(bars)
    return av, hma, ent_list, fish, trig, sig7, sig8


def draw_candles(draw, bars, start, end, px, py, plot_w, custom_color_fn=None):
    cw = max(2, int(plot_w / (end - start) * 0.58))
    for i in range(start, end):
        b = bars[i]
        x = px(i)
        bull = b.c >= b.o
        if custom_color_fn:
            col = custom_color_fn(i, bull)
        else:
            col = (38, 166, 154, 255) if bull else (239, 83, 80, 255)
        draw.line([(x, py(b.h)), (x, py(b.l))], fill=col, width=1)
        yt, yb = min(py(b.o), py(b.c)), max(py(b.o), py(b.c))
        if yb == yt:
            yb += 1
        draw.rectangle([x - cw // 2, yt, x + cw // 2, yb], fill=col)


def base_canvas(w, h, title, subtitle, bars, start, end, lo, hi, pad_b=50):
    img = Image.new('RGBA', (w, h), (10, 14, 22, 255))
    overlay = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    odraw = ImageDraw.Draw(overlay)
    f_t = load_font(20, True)
    f_s = load_font(12, False)

    pad_l, pad_r, pad_t = 40, 82, 72
    plot_w = w - pad_l - pad_r
    plot_h = h - pad_t - pad_b

    def px(idx):
        return pad_l + int((idx - start + 0.5) * plot_w / (end - start))

    def py(price):
        return pad_t + int((hi - price) / (hi - lo) * plot_h)

    for g in range(5):
        gy = pad_t + int(g * plot_h / 4)
        p_val = hi - g * (hi - lo) / 4
        draw.line([(pad_l, gy), (w - pad_r, gy)], fill=(24, 30, 44, 255), width=1)
        draw.text((w - pad_r + 8, gy - 7), f'{p_val:,.0f}', fill=(115, 128, 148, 255), font=f_s)

    draw.text((pad_l, 18), title, fill=(240, 246, 252, 255), font=f_t)
    draw.text((pad_l, 45), subtitle, fill=(139, 148, 158, 255), font=f_s)
    return img, overlay, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h


def render_style_a(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style A: Spectral Aura + Pulse Halos."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008
    for i in range(start, end):
        if math.isfinite(hma[i]) and math.isfinite(av[i]):
            lo = min(lo, hma[i] - 1.5 * av[i])
            hi = max(hi, hma[i] + 1.5 * av[i])

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style A: Spectral Aura + Pulse Halos',
        'Multi-layer translucent aura scales with Shannon order | Double-ring halos on turning points',
        bars, start, end, lo, hi
    )

    for i in range(start + 1, end):
        if not (math.isfinite(hma[i]) and math.isfinite(hma[i - 1]) and math.isfinite(av[i])):
            continue
        x0, x1 = px(i - 1), px(i)
        bull = hma[i] >= hma[i - 1]
        order = max(0.0, min(1.0, (1.0 - ent_list[i]) * 2.5))
        rgb = (0, 230, 185) if bull else (255, 75, 115)
        for mult, a_base in [(1.4, 30), (0.75, 60)]:
            a = int(a_base * (0.35 + 0.65 * order))
            odraw.polygon([
                (x0, py(hma[i - 1] + mult * av[i - 1])),
                (x1, py(hma[i] + mult * av[i])),
                (x1, py(hma[i] - mult * av[i])),
                (x0, py(hma[i - 1] - mult * av[i - 1])),
            ], fill=(*rgb, a))

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    for i in range(start + 1, end):
        if math.isfinite(hma[i]) and math.isfinite(hma[i - 1]):
            col = (0, 255, 200, 255) if hma[i] >= hma[i - 1] else (255, 90, 130, 255)
            draw.line([(px(i - 1), py(hma[i - 1])), (px(i), py(hma[i]))], fill=col, width=3)

    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0:
            x = px(i)
            y = py(bars[i].l) + 14 if s == 1 else py(bars[i].h) - 14
            col = (0, 255, 195, 255) if s == 1 else (255, 85, 125, 255)
            draw.ellipse([x - 8, y - 8, x + 8, y + 8], outline=col, width=2)
            draw.ellipse([x - 4, y - 4, x + 4, y + 4], fill=col)

    out = OUT_DIR / 'style_a_spectral_aura.png'
    img.convert('RGB').save(out)
    return out


def render_style_b(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style B: Bioluminescent Energy Spine + Micro-Sparks + Diamond Beacons."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style B: Bioluminescent Energy Spine + Diamond Beacons',
        'Crisp neon spine + Fisher-projected micro-ribbon + momentum sparks + diamond entry beacons',
        bars, start, end, lo, hi
    )

    # Projected Fisher offset line around HMA
    proj = [
        (hma[i] + 0.55 * av[i] * math.tanh(fish[i]))
        if (math.isfinite(hma[i]) and math.isfinite(av[i]) and math.isfinite(fish[i])) else math.nan
        for i in range(len(bars))
    ]

    for i in range(start + 1, end):
        if not (math.isfinite(hma[i]) and math.isfinite(proj[i]) and math.isfinite(hma[i - 1]) and math.isfinite(proj[i - 1])):
            continue
        bull = proj[i] >= hma[i]
        rgb = (56, 189, 248) if bull else (244, 114, 182)
        odraw.polygon([
            (px(i - 1), py(hma[i - 1])),
            (px(i), py(hma[i])),
            (px(i), py(proj[i])),
            (px(i - 1), py(proj[i - 1])),
        ], fill=(*rgb, 75))
        # Micro-sparks proportional to Fisher
        x = px(i)
        odraw.line([(x, py(hma[i])), (x, py(proj[i]))], fill=(*rgb, 170), width=2)

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    for i in range(start + 1, end):
        if math.isfinite(hma[i]) and math.isfinite(hma[i - 1]):
            col = (56, 220, 255, 255) if hma[i] >= hma[i - 1] else (244, 114, 182, 255)
            draw.line([(px(i - 1), py(hma[i - 1])), (px(i), py(hma[i]))], fill=col, width=3)
        if math.isfinite(proj[i]) and math.isfinite(proj[i - 1]):
            draw.line([(px(i - 1), py(proj[i - 1])), (px(i), py(proj[i]))], fill=(255, 255, 255, 160), width=1)

    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0:
            x = px(i)
            y = py(bars[i].l) + 15 if s == 1 else py(bars[i].h) - 15
            col = (56, 230, 255, 255) if s == 1 else (255, 105, 180, 255)
            r = 7
            draw.polygon([(x, y - r), (x + r, y), (x, y + r), (x - r, y)], fill=col, outline=(255, 255, 255, 220))

    out = OUT_DIR / 'style_b_energy_spine.png'
    img.convert('RGB').save(out)
    return out


def render_style_c(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style C: Thermal Regime Curtains + Laser Trend Rail + Risk Brackets."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.990
    hi = max(b.h for b in view) * 1.010

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 680,
        'Style C: Thermal Regime Curtains + Laser Rail',
        'Vertical background curtains show ordered trend vs chop | Clean laser rail + SL/TP brackets',
        bars, start, end, lo, hi
    )

    step_w = max(2, int(plot_w / (end - start)) + 1)
    for i in range(start, end):
        if not math.isfinite(hma[i]) or not math.isfinite(hma[i - 1]):
            continue
        x = px(i)
        order = max(0.0, min(1.0, (0.90 - ent_list[i]) * 3.0))
        if order > 0.15:
            bull = hma[i] >= hma[i - 1]
            rgb = (16, 185, 129) if bull else (239, 68, 68)
            a = int(38 * order)
            odraw.rectangle([x - step_w // 2, pad_t, x + step_w // 2, pad_t + plot_h], fill=(*rgb, a))

    img = Image.alpha_composite(img, ov)
    draw = ImageDraw.Draw(img)
    draw_candles(draw, bars, start, end, px, py, plot_w)

    for i in range(start + 1, end):
        if math.isfinite(hma[i]) and math.isfinite(hma[i - 1]):
            col = (52, 211, 153, 255) if hma[i] >= hma[i - 1] else (248, 113, 113, 255)
            draw.line([(px(i - 1), py(hma[i - 1])), (px(i), py(hma[i]))], fill=col, width=2)

    # Signals with mini SL/TP bracket
    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0 and math.isfinite(av[i]):
            x = px(i)
            entry = bars[i].c
            sl = entry - 2.0 * av[i] if s == 1 else entry + 2.0 * av[i]
            tp = entry + 4.0 * av[i] if s == 1 else entry - 4.0 * av[i]
            col = (52, 211, 153, 255) if s == 1 else (248, 113, 113, 255)
            # Bracket ticks
            draw.line([(x, py(sl)), (x + 12, py(sl))], fill=(248, 113, 113, 200), width=2)
            draw.line([(x, py(tp)), (x + 12, py(tp))], fill=(52, 211, 153, 200), width=2)
            draw.line([(x, py(sl)), (x, py(tp))], fill=(255, 255, 255, 90), width=1)
            # Arrow triangle
            y = py(bars[i].l) + 12 if s == 1 else py(bars[i].h) - 12
            if s == 1:
                draw.polygon([(x, y - 6), (x - 6, y + 5), (x + 6, y + 5)], fill=col)
            else:
                draw.polygon([(x, y + 6), (x - 6, y - 5), (x + 6, y - 5)], fill=col)

    out = OUT_DIR / 'style_c_regime_curtains.png'
    img.convert('RGB').save(out)
    return out


def render_style_d(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end):
    """Style D: Candle-Tinting + Constellation Nodes + Lower Fisher/Entropy Wave Sub-Panel."""
    view = bars[start:end]
    lo = min(b.l for b in view) * 0.992
    hi = max(b.h for b in view) * 1.008

    # Leave 210px at bottom for sub-panel
    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1200, 740,
        'Style D: Regime-Tinted Candles + Lower Fisher-Entropy Wave',
        'Candles glow by Fisher+Entropy regime | Dedicated lower wave panel for Fisher Flow & Order',
        bars, start, end, lo, hi, pad_b=230
    )

    def candle_tint(i, bull):
        f = fish[i] if math.isfinite(fish[i]) else 0.0
        ordered = ent_list[i] < 0.88
        if not ordered:
            return (100, 116, 139, 255) if bull else (71, 85, 105, 255)  # muted slate in chop
        if f > 0.15:
            return (0, 245, 212, 255) if bull else (14, 165, 233, 255)
        elif f < -0.15:
            return (251, 146, 60, 255) if bull else (244, 63, 94, 255)
        return (148, 163, 184, 255)

    draw_candles(draw, bars, start, end, px, py, plot_w, custom_color_fn=candle_tint)

    # Subtle dotted HMA guide
    for i in range(start + 1, end):
        if math.isfinite(hma[i]) and math.isfinite(hma[i - 1]):
            draw.line([(px(i - 1), py(hma[i - 1])), (px(i), py(hma[i]))], fill=(226, 232, 240, 150), width=2)

    # Constellation nodes on signals
    for i in range(start, end):
        s = sig7[i] if sig7[i] != 0 else sig8[i]
        if s != 0:
            x = px(i)
            y = py(bars[i].l) + 14 if s == 1 else py(bars[i].h) - 14
            col = (0, 245, 212, 255) if s == 1 else (244, 63, 94, 255)
            draw.ellipse([x - 5, y - 5, x + 5, y + 5], fill=col, outline=(255, 255, 255, 230))

    # Sub-panel (Fisher Wave + Trigger)
    sub_top = pad_t + plot_h + 28
    sub_h = 160
    sub_mid = sub_top + sub_h // 2
    draw.rectangle([pad_l, sub_top, 1200 - pad_r, sub_top + sub_h], fill=(15, 20, 30, 255), outline=(35, 44, 62, 255))
    draw.line([(pad_l, sub_mid), (1200 - pad_r, sub_mid)], fill=(55, 65, 85, 255), width=1)
    f_s = load_font(11)
    draw.text((pad_l + 8, sub_top + 6), 'Fisher Fractal Wave + Trigger', fill=(148, 163, 184, 255), font=f_s)

    f_vals = [fish[i] for i in range(start, end) if math.isfinite(fish[i])]
    f_max = max(1.5, max((abs(v) for v in f_vals), default=1.5))

    def psy(val):
        return sub_mid - int((val / f_max) * (sub_h * 0.42))

    ov2 = Image.new('RGBA', img.size, (0, 0, 0, 0))
    od2 = ImageDraw.Draw(ov2)
    for i in range(start + 1, end):
        if math.isfinite(fish[i]) and math.isfinite(fish[i - 1]):
            rgb = (0, 245, 212) if fish[i] >= 0 else (244, 63, 94)
            od2.polygon([
                (px(i - 1), sub_mid),
                (px(i - 1), psy(fish[i - 1])),
                (px(i), psy(fish[i])),
                (px(i), sub_mid),
            ], fill=(*rgb, 65))
    img = Image.alpha_composite(img, ov2)
    draw = ImageDraw.Draw(img)

    for i in range(start + 1, end):
        if math.isfinite(fish[i]) and math.isfinite(fish[i - 1]):
            col = (0, 245, 212, 255) if fish[i] >= 0 else (244, 63, 94, 255)
            draw.line([(px(i - 1), psy(fish[i - 1])), (px(i), psy(fish[i]))], fill=col, width=2)
        if math.isfinite(trig[i]) and math.isfinite(trig[i - 1]):
            draw.line([(px(i - 1), psy(trig[i - 1])), (px(i), psy(trig[i]))], fill=(250, 204, 21, 200), width=1)

    out = OUT_DIR / 'style_d_constellation_wave.png'
    img.convert('RGB').save(out)
    return out


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    bars = load_bars('BTCUSDT')
    av, hma, ent_list, fish, trig, sig7, sig8 = compute_indicator_series(bars)
    start, end = len(bars) - 150, len(bars)

    paths = [
        render_style_a(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
        render_style_b(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
        render_style_c(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
        render_style_d(bars, av, hma, ent_list, fish, trig, sig7, sig8, start, end),
    ]

    # Build 2x2 grid
    imgs = [Image.open(p).resize((900, 520), Image.Resampling.LANCZOS) for p in paths]
    grid = Image.new('RGB', (1820, 1060), (8, 11, 17))
    grid.paste(imgs[0], (10, 10))
    grid.paste(imgs[1], (910, 10))
    grid.paste(imgs[2], (10, 530))
    grid.paste(imgs[3], (910, 530))
    grid.save(OUT_DIR / 'visual_styles_4up.png')
    print('Generated 4 visual styles + 4-up grid in', OUT_DIR)


if __name__ == '__main__':
    main()
