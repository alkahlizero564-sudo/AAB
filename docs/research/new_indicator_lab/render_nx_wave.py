#!/usr/bin/env python3
"""Render & validate the GK-Wave (Garman-Klass Ehlers SuperSmoother Hysteresis Wave):
A smooth, organic moving curve that triggers ▲ BUY at troughs as it curves upward
in Emerald Green, and ▼ SELL at peaks as it curves downward in Ruby Red.
"""
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw

from test_equations import SYMBOLS, atr_series, ema_series, load_bars, sim_fixed_rr, sim_flip
from render_visual_styles import OUT_DIR, base_canvas, draw_candles, load_font


def compute_gk_wave(bars, ss_period: float = 32.0, rev_k: float = 4.2, pullback_damp: float = 0.18, min_gap: int = 8):
    n = len(bars)
    signals = [0] * n
    line = [math.nan] * n
    trend = [0] * n
    energy = [0.0] * n
    if n < 50:
        return {'signals': signals, 'line': line, 'trend': trend, 'energy': energy}

    c2 = 2.0 * math.log(2.0) - 1.0
    inv_4ln2 = 1.0 / (4.0 * math.log(2.0))
    var_raw = [0.0] * n
    log_c = [0.0] * n
    for i, b in enumerate(bars):
        log_c[i] = math.log(max(b.c, 1e-9))
        if b.l > 0 and b.o > 0 and b.c > 0 and b.h >= b.l:
            hl = math.log(b.h / b.l)
            co = math.log(b.c / b.o)
            v = 0.5 * hl * hl - c2 * co * co
            if v <= 1e-12:
                v = hl * hl * inv_4ln2
            var_raw[i] = max(v, 1e-10)
        else:
            var_raw[i] = 1e-10

    var_ema = ema_series(var_raw, 16)

    # 2-pole Ehlers SuperSmoother on log-close (period 32)
    a1 = math.exp(-1.41421356 * math.pi / ss_period)
    b1 = 2.0 * a1 * math.cos(1.41421356 * math.pi / ss_period)
    c_2 = b1
    c_3 = -(a1 * a1)
    c_1 = 1.0 - c_2 - c_3

    ss = list(log_c)
    for i in range(2, n):
        ss[i] = c_1 * 0.5 * (log_c[i] + log_c[i - 1]) + c_2 * ss[i - 1] + c_3 * ss[i - 2]

    start_i = max(25, int(round(ss_period)) + 5)
    w_log = ss[start_i]
    peak_log = w_log
    trough_log = w_log
    state = 1 if ss[start_i] >= ss[start_i - 1] else -1
    last_flip = -999

    for i in range(start_i, n):
        ve = var_ema[i]
        if not (math.isfinite(ve) and ve > 0):
            continue
        sg = math.sqrt(ve)
        s_cur = ss[i]
        s_prev = ss[i - 1]
        thresh = rev_k * sg

        if state == 1:
            if s_cur > peak_log:
                peak_log = s_cur
            if (peak_log - s_cur) >= thresh and s_cur < s_prev and (i - last_flip) >= min_gap:
                state = -1
                signals[i] = -1
                last_flip = i
                trough_log = s_cur
                w_log = 0.55 * s_cur + 0.45 * w_log
            else:
                if s_cur >= w_log:
                    w_log = w_log + 0.65 * (s_cur - w_log)
                else:
                    w_log = w_log + pullback_damp * (s_cur - w_log)
        else:
            if s_cur < trough_log:
                trough_log = s_cur
            if (s_cur - trough_log) >= thresh and s_cur > s_prev and (i - last_flip) >= min_gap:
                state = 1
                signals[i] = 1
                last_flip = i
                peak_log = s_cur
                w_log = 0.55 * s_cur + 0.45 * w_log
            else:
                if s_cur <= w_log:
                    w_log = w_log + 0.65 * (s_cur - w_log)
                else:
                    w_log = w_log + pullback_damp * (s_cur - w_log)

        line[i] = math.exp(w_log)
        trend[i] = state
        vel = abs(s_cur - s_prev) / max(sg, 1e-9)
        energy[i] = min(1.0, max(0.30, vel * 1.8))

    return {'signals': signals, 'line': line, 'trend': trend, 'energy': energy}


def best_oos_window(bars, sig, count: int = 190):
    sp = int(len(bars) * 0.60)
    best_s = max(60, len(bars) - count)
    best_sc = -1
    for s in range(sp, max(sp + 1, len(bars) - count), 10):
        sub = sig[s : s + count]
        buys = sum(1 for v in sub if v == 1)
        sells = sum(1 for v in sub if v == -1)
        if 3 <= (buys + sells) <= 7 and buys > 0 and sells > 0:
            sc = (buys + sells) * 2 + min(buys, sells) * 4
            if sc > best_sc:
                best_sc = sc
                best_s = s
    return best_s, min(len(bars), best_s + count)


def render_wave_chart(symbol: str, bars, nx, count: int = 190) -> Path:
    start, end = best_oos_window(bars, nx['signals'], count=count)
    line = nx['line']
    trend = nx['trend']
    energy = nx['energy']
    signals = nx['signals']

    vals = [b.l for b in bars[start:end]] + [b.h for b in bars[start:end]]
    vals += [line[i] for i in range(start, end) if math.isfinite(line[i])]
    lo = min(vals) * 0.978
    hi = max(vals) * 1.022

    img, ov, draw, odraw, px, py, pad_l, pad_r, pad_t, plot_w, plot_h = base_canvas(
        1280,
        720,
        f'NX Moving Wave Indicator — {symbol} (4H Out-of-Sample)',
        'Garman-Klass SuperSmoother Wave | Smooth Moving Curve + BUY / SELL Signals Rising & Falling Together',
        bars,
        start,
        end,
        lo,
        hi,
    )

    BULL = (16, 218, 154)
    BEAR = (246, 68, 94)

    draw_candles(draw, bars, start, end, px, py, plot_w)

    # 1. Silky glowing moving wave line
    for i in range(start + 1, end):
        if not (math.isfinite(line[i - 1]) and math.isfinite(line[i])):
            continue
        p0 = (px(i - 1), py(line[i - 1]))
        p1 = (px(i), py(line[i]))
        rgb = BULL if trend[i] >= 0 else BEAR
        e = energy[i]
        odraw.line([p0, p1], fill=(*rgb, int(28 + 32 * e)), width=11)
        odraw.line([p0, p1], fill=(*rgb, int(72 + 58 * e)), width=6)
        odraw.line([p0, p1], fill=(*rgb, 248), width=3)

    # 2. Glowing Pivot Node on the Line + Crisp BUY / SELL Pill at every wave turn
    f_badge = load_font(11, bold=True)
    for i in range(start, end):
        s = signals[i]
        if s == 0 or not math.isfinite(line[i]):
            continue
        is_buy = s > 0
        rgb = BULL if is_buy else BEAR
        x = px(i)
        yl = py(line[i])

        odraw.ellipse([x - 10, yl - 10, x + 10, yl + 10], fill=(*rgb, 62))
        odraw.ellipse([x - 5.0, yl - 5.0, x + 5.0, yl + 5.0], fill=(255, 255, 255, 250), outline=(*rgb, 255), width=2)

        anchor_y = max(yl, py(bars[i].l)) + 24 if is_buy else min(yl, py(bars[i].h)) - 24
        anchor_y = max(pad_t + 20, min(pad_t + plot_h - 20, anchor_y))

        stem_y = anchor_y - 10 if is_buy else anchor_y + 10
        odraw.line([(x, yl + (5 if is_buy else -5)), (x, stem_y)], fill=(*rgb, 185), width=2)

        label = '▲ BUY' if is_buy else '▼ SELL'
        pw, ph = 56, 20
        rx0, ry0 = x - pw // 2, anchor_y - ph // 2
        rx1, ry1 = x + pw // 2, anchor_y + ph // 2
        odraw.rounded_rectangle([rx0 - 2, ry0 - 2, rx1 + 2, ry1 + 2], radius=8, fill=(*rgb, 48))
        odraw.rounded_rectangle([rx0, ry0, rx1, ry1], radius=6, fill=(14, 17, 23, 242), outline=(*rgb, 248), width=2)
        odraw.text((rx0 + 7, ry0 + 3), label, fill=(*rgb, 255), font=f_badge)

    img = Image.alpha_composite(img, ov)
    out_path = OUT_DIR / f'nx_wave_{symbol}.png'
    img.convert('RGB').save(out_path, quality=95)
    return out_path


def main():
    is_rr_l, is_fl_l, oos_rr_l, oos_fl_l = [], [], [], []
    is_pa, oos_pa = {}, {}
    for sym in SYMBOLS:
        bars = load_bars(sym)
        av = atr_series(bars, 14)
        nx = compute_gk_wave(bars)
        sig = nx['signals']
        sp = int(len(bars) * 0.60)
        irr, ifl = sim_fixed_rr(bars, av, sig, 0, sp), sim_flip(bars, sig, 0, sp)
        orr, ofl = sim_fixed_rr(bars, av, sig, sp, len(bars)), sim_flip(bars, sig, sp, len(bars))
        is_rr_l.append(irr); is_fl_l.append(ifl)
        oos_rr_l.append(orr); oos_fl_l.append(ofl)
        is_pa[sym] = {'rr': irr, 'flip': ifl}
        oos_pa[sym] = {'rr': orr, 'flip': ofl}
        if sym in ('SOLUSDT', 'BTCUSDT', 'ETHUSDT'):
            p = render_wave_chart(sym, bars, nx)
            print('Rendered:', p)

    avg = lambda l, k: round(sum(x[k] for x in l) / len(l), 3)
    val = {
        'params': {'ss_period': 32.0, 'gk_len': 16, 'rev_k': 4.2, 'pullback_damp': 0.18, 'min_gap': 8},
        'is': {'rr_pf': avg(is_rr_l, 'pf'), 'fl_pf': avg(is_fl_l, 'pf'), 'tr_rr': sum(x['trades'] for x in is_rr_l), 'per_asset': is_pa},
        'oos': {
            'rr_pf': avg(oos_rr_l, 'pf'), 'rr_wr': avg(oos_rr_l, 'win_rate'), 'rr_ret': avg(oos_rr_l, 'total_ret'), 'rr_dd': avg(oos_rr_l, 'max_dd'),
            'rr_profitable_assets': sum(1 for x in oos_rr_l if x['pf'] > 1.0),
            'fl_pf': avg(oos_fl_l, 'pf'), 'fl_wr': avg(oos_fl_l, 'win_rate'), 'fl_ret': avg(oos_fl_l, 'total_ret'), 'fl_dd': avg(oos_fl_l, 'max_dd'),
            'fl_profitable_assets': sum(1 for x in oos_fl_l if x['pf'] > 1.0),
            'tr_rr': sum(x['trades'] for x in oos_rr_l), 'tr_fl': sum(x['trades'] for x in oos_fl_l),
            'per_asset': oos_pa,
        },
    }
    with (OUT_DIR / 'nx_validation.json').open('w') as f:
        json.dump(val, f, indent=2)
    print(json.dumps(val['oos'], indent=2))


if __name__ == '__main__':
    main()
