from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
import math
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

OUT = Path(__file__).parent

@dataclass
class Bar:
    o: float
    h: float
    l: float
    c: float


def atr(bars, p=3):
    out = [math.nan] * len(bars)
    tr = [0.0] * len(bars)
    for i in range(1, len(bars)):
        tr[i] = max(bars[i].h - bars[i].l, abs(bars[i].h - bars[i-1].c), abs(bars[i].l - bars[i-1].c))
    a = sum(tr[1:p+1]) / p
    out[p] = a
    for i in range(p + 1, len(bars)):
        a = (a * (p - 1) + tr[i]) / p
        out[i] = a
    return out


def make_case(direction):
    # A compact deterministic sequence: confirmed swing, liquidity sweep,
    # displacement/BOS with FVG, then retest and confirmation.
    if direction > 0:
        bars = [
            Bar(100, 101, 99, 100), Bar(100, 102, 99.5, 101),
            Bar(100, 101, 98, 99), Bar(99, 103, 99, 102),
            Bar(102, 101, 100.5, 100.8),
            Bar(97, 99.5, 96, 98.5),  # sweep low
            Bar(102.0, 106, 101.8, 105.5),    # BOS + bullish FVG
            Bar(105.5, 101.0, 100.6, 100.8),  # return to OB/FVG
            Bar(100.8, 102.5, 100.4, 102.0),  # bullish confirmation
            Bar(102.0, 103.0, 101.5, 102.5),
        ]
    else:
        bars = [
            Bar(100, 99.0, 99, 99.0), Bar(99.5, 98.5, 98, 98.5),
            Bar(98.5, 100.0, 97, 98), Bar(98, 98.0, 97.5, 97.8),
            Bar(99.8, 99.5, 99.5, 99.8),
            Bar(99.0, 100.5, 99.0, 99.2),    # sweep high
            Bar(99.2, 99.0, 95.5, 96.0),    # BOS + bearish FVG
            Bar(96.0, 99.8, 94.0, 95.0),    # return to OB/FVG + bearish confirmation
            Bar(99.3, 97.5, 96.8, 97.0),    # bearish confirmation
            Bar(97.0, 97.2, 95.8, 96.2),
        ]
    return bars


def scan(bars, direction):
    w, a = 2, atr(bars)
    last_high = last_low = None
    last_high_i = last_low_i = -1
    pending = 0
    sweep_i = -1
    zones = []
    signals = []
    for i in range(2*w, len(bars)-1):
        p = i-w
        if all(bars[p].h > bars[j].h for j in range(p-w, p+w+1) if j != p):
            last_high, last_high_i = bars[p].h, p
        if all(bars[p].l < bars[j].l for j in range(p-w, p+w+1) if j != p):
            last_low, last_low_i = bars[p].l, p
        if last_high_i >= 0 and bars[i].h > last_high and bars[i].c < last_high:
            pending, sweep_i = -1, i
        elif last_low_i >= 0 and bars[i].l < last_low and bars[i].c > last_low:
            pending, sweep_i = 1, i
        bull_bos = pending == 1 and last_high_i < sweep_i and bars[i].c > last_high
        bear_bos = pending == -1 and last_low_i < sweep_i and bars[i].c < last_low
        if not (bull_bos or bear_bos):
            continue
        d = 1 if bull_bos else -1
        ob = next((j for j in range(i-1, max(-1, i-7), -1)
                   if (d > 0 and bars[j].c < bars[j].o) or (d < 0 and bars[j].c > bars[j].o)), None)
        if ob is None or i < 2: continue
        left, right = bars[i-2], bars[i]
        if d > 0 and right.l - left.h < a[i] * .1: continue
        if d < 0 and left.l - right.h < a[i] * .1: continue
        ob_top = max(bars[ob].o, bars[ob].c) if d > 0 else bars[ob].h
        ob_bottom = bars[ob].l if d > 0 else min(bars[ob].o, bars[ob].c)
        fvg_top, fvg_bottom = (right.l, left.h) if d > 0 else (left.l, right.h)
        zones.append((d, ob_top, ob_bottom, fvg_top, fvg_bottom, sweep_i, i, ob))
        pending = 0
    for z in zones:
        d, ot, ob, ft, fb, si, bi, oi = z
        top, bottom = min(ot, ft), max(ob, fb)
        if top <= bottom: continue
        for i in range(bi+1, len(bars)-1):
            b, prev = bars[i], bars[i-1]
            touched = b.l <= top and b.h >= bottom
            confirm = (d > 0 and b.c > b.o and b.c > prev.h) or (d < 0 and b.c < b.o and b.c < prev.l)
            if touched and confirm:
                entry = b.c
                stop = (min(ob, ob) - a[i]*.15) if d > 0 else (max(ot, ot) + a[i]*.15)
                risk = abs(entry-stop)
                signals.append({'i': i, 'dir': d, 'entry': entry, 'stop': stop, 'tp1': entry+d*risk*1.1, 'tp2': entry+d*risk*2.5, 'sweep': si, 'bos': bi, 'ob': oi})
                break
    return zones, signals


def plot_case(bars, signal, filename):
    d = signal['dir']; fig, ax = plt.subplots(figsize=(12, 5), dpi=140)
    ax.set_facecolor('#0f172a'); fig.patch.set_facecolor('#0b1020')
    for i,b in enumerate(bars):
        color = '#20d6a0' if b.c >= b.o else '#ff5d73'
        ax.vlines(i,b.l,b.h,color=color); ax.add_patch(Rectangle((i-.3,min(b.o,b.c)),.6,max(abs(b.c-b.o),.03),color=color))
    ax.axhline(signal['entry'],color='white',ls='--',label='Entry')
    ax.axhline(signal['stop'],color='#ff5d73',ls='--',label='Stop')
    ax.axhline(signal['tp1'],color='#20d6a0',ls='--',label='TP1 1.1R')
    ax.axhline(signal['tp2'],color='#38bdf8',ls='--',label='TP2 2.5R')
    ax.scatter(signal['i'], bars[signal['i']].l if d>0 else bars[signal['i']].h, s=220, marker='^' if d>0 else 'v', color='#20d6a0' if d>0 else '#ff5d73', edgecolor='white', zorder=4)
    ax.set_title('SMC BUY' if d>0 else 'SMC SELL',color='white'); ax.legend(frameon=False); ax.grid(alpha=.2); ax.tick_params(colors='white')
    fig.tight_layout(); fig.savefig(OUT/filename, facecolor=fig.get_facecolor()); plt.close(fig)

for d, name in [(1,'smc-demand-buy.png'),(-1,'smc-supply-sell.png')]:
    zones, signals = scan(make_case(d), d)
    assert zones, f'No zone for {d}'
    assert signals and signals[0]['dir'] == d, f'No signal for {d}'
    assert signals[0]['tp1'] != signals[0]['entry'] and signals[0]['tp2'] != signals[0]['entry']
    plot_case(make_case(d), signals[0], name)
print('SMC synthetic tests: PASS')
print('BUY: liquidity sweep -> bullish BOS -> OB/FVG retest -> confirmation')
print('SELL: liquidity sweep -> bearish BOS -> OB/FVG retest -> confirmation')
