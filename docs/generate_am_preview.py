import numpy as np
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

np.random.seed(7)
plt.style.use('dark_background')
fig, axes = plt.subplots(2, 1, figsize=(14, 9), dpi=160, facecolor='#0c111b')


def panel(ax, sell=False):
    n = 46
    x = np.arange(n)
    close = 100 + np.cumsum(np.random.normal(0.04 if not sell else -0.03, 0.42, n))
    # Stable section around the reference candle.
    close[24:29] = [101.0, 101.2, 100.8, 101.1, 101.0]
    if sell:
        close[30:34] = [101.0, 101.4, 98.9, 98.4]
    else:
        close[30:34] = [101.0, 100.2, 102.0, 102.5]
    op = np.r_[close[0], close[:-1]] + np.random.normal(0, 0.12, n)
    high = np.maximum(op, close) + np.random.uniform(0.18, 0.45, n)
    low = np.minimum(op, close) - np.random.uniform(0.18, 0.45, n)
    # Reference CRT candle and sweep candle.
    op[28], close[28], high[28], low[28] = 100.9, 101.0, 102.0, 99.0
    if sell:
        op[29], close[29], high[29], low[29] = 101.0, 99.6, 102.8, 98.9
    else:
        op[29], close[29], high[29], low[29] = 100.7, 101.2, 101.6, 98.6
    op[30], close[30], high[30], low[30] = ((101.2, 102.0, 102.8, 100.8) if not sell else (99.6, 98.9, 100.0, 98.1))

    for i in range(n):
        color = '#26d07c' if close[i] >= op[i] else '#ff5c68'
        ax.vlines(i, low[i], high[i], color=color, linewidth=1.0, alpha=0.9)
        y = min(op[i], close[i])
        height = max(abs(close[i] - op[i]), 0.035)
        ax.add_patch(Rectangle((i - 0.32, y), 0.64, height, facecolor=color, edgecolor=color, linewidth=0.5))

    rtop, rbot = 102.0, 99.0
    mid = (rtop + rbot) / 2
    zone_color = '#ff5c68' if sell else '#26d07c'
    ax.axhspan(rbot if not sell else mid, mid if not sell else rtop, xmin=0.60, xmax=0.79, color=zone_color, alpha=0.13)
    ax.add_patch(Rectangle((28 - 0.5, rbot), 1.0, rtop-rbot, fill=False, edgecolor='#f5c451', linewidth=1.4, linestyle='--'))
    ax.text(28, rtop + 0.18, 'CRT RANGE', color='#f5c451', ha='center', fontsize=9, weight='bold')

    entry = close[30]
    stop = (low[29] - 0.32) if not sell else (high[29] + 0.32)
    risk = abs(entry - stop)
    target = entry + (2 * risk if not sell else -2 * risk)
    ax.axhline(entry, color='#d8dee9', linewidth=1.2, linestyle='-', alpha=0.9)
    ax.axhline(stop, color='#ff5c68', linewidth=1.0, linestyle='--')
    ax.axhline(target, color='#26d07c', linewidth=1.0, linestyle='--')
    ax.text(45.6, entry, 'ENTRY', color='#d8dee9', va='center', ha='right', fontsize=8, weight='bold')
    ax.text(45.6, stop, 'SL', color='#ff5c68', va='center', ha='right', fontsize=8, weight='bold')
    ax.text(45.6, target, 'TP 1R', color='#26d07c', va='center', ha='right', fontsize=8, weight='bold')

    sx, sy = 29, low[29] if not sell else high[29]
    ax.annotate('SWEEP + RECLAIM', xy=(sx, sy), xytext=(sx-10, sy + (1.9 if not sell else -1.7)),
                arrowprops=dict(arrowstyle='->', color='#f5c451', lw=1.3), color='#f5c451', fontsize=9, weight='bold')
    ax.annotate('AM BUY' if not sell else 'AM SELL', xy=(30, close[30]), xytext=(33, close[30] + (1.0 if not sell else -1.0)),
                arrowprops=dict(arrowstyle='->', color=zone_color, lw=1.5), color=zone_color, fontsize=11, weight='bold')
    ax.text(31.1, (rbot+mid)/2 if not sell else (mid+rtop)/2, 'DEMAND ZONE' if not sell else 'SUPPLY ZONE', color=zone_color, fontsize=8, weight='bold', rotation=90, va='center')

    ax.set_xlim(-1, 46)
    ax.set_xticks([])
    ax.grid(axis='y', color='#263244', alpha=0.45, linewidth=0.7)
    for s in ax.spines.values():
        s.set_color('#334155')
    ax.tick_params(colors='#94a3b8', labelsize=8)

panel(axes[0], sell=False)
panel(axes[1], sell=True)
axes[0].set_title('AM — CRT + Supply & Demand | BUY example', loc='left', color='#e7edf7', fontsize=13, weight='bold', pad=10)
axes[1].set_title('AM — CRT + Supply & Demand | SELL example', loc='left', color='#e7edf7', fontsize=13, weight='bold', pad=10)
fig.text(0.01, 0.01, 'Illustrative chart preview — not a profit guarantee. Entry follows sweep, reclaim and confirmation.', color='#94a3b8', fontsize=8)
fig.tight_layout(rect=[0, 0.025, 1, 1])
fig.savefig('/home/ubuntu/AAB/docs/am-preview.png', bbox_inches='tight', facecolor=fig.get_facecolor())
