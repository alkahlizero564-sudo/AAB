from __future__ import annotations

from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

OUT = Path(__file__).parent


def ema(values: np.ndarray, length: int) -> np.ndarray:
    alpha = 2.0 / (length + 1.0)
    result = np.empty_like(values, dtype=float)
    result[0] = values[0]
    for i in range(1, len(values)):
        result[i] = alpha * values[i] + (1 - alpha) * result[i - 1]
    return result


def make_chart(path: Path, direction: int) -> None:
    rng = np.random.default_rng(17 if direction > 0 else 23)
    n = 86
    x = np.arange(n)
    base = 100 + np.cumsum(rng.normal(0.05 * direction, 0.48, n))
    if direction > 0:
        base[48:58] -= np.linspace(0, 5.2, 10)
        base[58:] += np.linspace(0, 8.0, n - 58)
        signal_i = 59
        swing = base[signal_i - 1] + 1.25
        entry = base[signal_i] + 0.75
        stop = entry - 3.0
        tp1 = entry + 4.5
        tp2 = entry + 7.5
        title = "VO — Selective BUY setup"
        subtitle = "Liquidity sweep + bullish structure break + displacement"
    else:
        base[48:58] += np.linspace(0, 5.2, 10)
        base[58:] -= np.linspace(0, 8.0, n - 58)
        signal_i = 59
        swing = base[signal_i - 1] - 1.25
        entry = base[signal_i] - 0.75
        stop = entry + 3.0
        tp1 = entry - 4.5
        tp2 = entry - 7.5
        title = "VO — Selective SELL setup"
        subtitle = "Liquidity sweep + bearish structure break + displacement"

    close = base + rng.normal(0, 0.18, n)
    open_ = np.r_[close[0], close[:-1] + rng.normal(0, 0.22, n - 1)]
    high = np.maximum(open_, close) + rng.uniform(0.22, 0.75, n)
    low = np.minimum(open_, close) - rng.uniform(0.22, 0.75, n)
    if direction > 0:
        low[signal_i] = swing - 1.1
        close[signal_i] = entry
        high[signal_i] = entry + 1.0
    else:
        high[signal_i] = swing + 1.1
        close[signal_i] = entry
        low[signal_i] = entry - 1.0

    fast = ema(close, 21)
    slow = ema(close, 55)

    plt.style.use("dark_background")
    fig, ax = plt.subplots(figsize=(14, 7.5), dpi=160)
    fig.patch.set_facecolor("#0b1020")
    ax.set_facecolor("#0f172a")

    for i in range(n):
        color = "#20d6a0" if close[i] >= open_[i] else "#ff5d73"
        ax.vlines(i, low[i], high[i], color=color, linewidth=1.0, alpha=0.95)
        bottom = min(open_[i], close[i])
        height = max(abs(close[i] - open_[i]), 0.04)
        ax.add_patch(Rectangle((i - 0.32, bottom), 0.64, height,
                               facecolor=color, edgecolor=color, linewidth=0.6))

    ax.plot(x, fast, color="#b66dff", linewidth=1.5, label="EMA 21")
    ax.plot(x, slow, color="#ffc857", linewidth=2.0, label="EMA 55")

    ax.axvspan(signal_i - 5, signal_i + 8, color="#20d6a0" if direction > 0 else "#ff5d73", alpha=0.06)
    ax.axhline(entry, color="#d8dee9", linestyle=(0, (5, 4)), linewidth=1.1)
    ax.axhline(stop, color="#ff5d73", linestyle=(0, (5, 4)), linewidth=1.1)
    ax.axhline(tp1, color="#20d6a0", linestyle=(0, (5, 4)), linewidth=1.1)
    ax.axhline(tp2, color="#20d6a0", linestyle=(0, (5, 4)), linewidth=1.1)

    ax.annotate("Liquidity sweep", xy=(signal_i, low[signal_i] if direction > 0 else high[signal_i]),
                xytext=(signal_i - 15, low[signal_i] - 2.7 if direction > 0 else high[signal_i] + 2.7),
                arrowprops=dict(arrowstyle="->", color="#60a5fa", lw=1.2), color="#93c5fd", fontsize=10)
    ax.annotate("Confirmed structure break", xy=(signal_i - 1, close[signal_i - 1]),
                xytext=(signal_i - 25, close[signal_i - 1] + (3.2 if direction > 0 else -3.2)),
                arrowprops=dict(arrowstyle="->", color="#c084fc", lw=1.2), color="#d8b4fe", fontsize=10)

    marker_y = low[signal_i] - 0.8 if direction > 0 else high[signal_i] + 0.8
    ax.scatter([signal_i], [marker_y], marker="^" if direction > 0 else "v",
               s=180, color="#20d6a0" if direction > 0 else "#ff5d73", zorder=8)
    ax.text(signal_i + 1.1, marker_y + (0.2 if direction > 0 else -0.2),
            "VO BUY" if direction > 0 else "VO SELL", color="white", fontsize=11, weight="bold",
            bbox=dict(boxstyle="round,pad=0.3", fc="#168f72" if direction > 0 else "#b83e55", ec="none"))

    levels = [(entry, "Entry", "#d8dee9"), (stop, "Stop", "#ff5d73"),
              (tp1, "TP1 · 1.5R", "#20d6a0"), (tp2, "TP2 · 2.5R", "#20d6a0")]
    for price, label, color in levels:
        ax.text(n - 0.8, price, f"{label}  {price:.2f}", color=color, fontsize=9,
                ha="right", va="bottom", bbox=dict(boxstyle="round,pad=0.22", fc="#111827", ec=color, alpha=0.9))

    ax.text(0.015, 0.965, title, transform=ax.transAxes, fontsize=16, weight="bold", color="white", va="top")
    ax.text(0.015, 0.925, subtitle, transform=ax.transAxes, fontsize=10, color="#94a3b8", va="top")
    ax.text(0.015, 0.055, "Illustrative preview · synthetic candles · not a trading result", transform=ax.transAxes,
            fontsize=9, color="#64748b")
    ax.text(0.985, 0.055, "Score 6/6 · confirmed candle", transform=ax.transAxes,
            fontsize=9, color="#cbd5e1", ha="right")

    ax.set_xlim(-1, n + 2)
    ax.set_ylim(min(low) - 2.0, max(high) + 2.0)
    ax.grid(axis="y", color="#334155", alpha=0.35, linewidth=0.7)
    ax.set_xticks(np.arange(0, n, 10))
    ax.set_xlabel("Completed candles", color="#64748b")
    ax.set_ylabel("Price", color="#64748b")
    ax.tick_params(colors="#94a3b8")
    for spine in ax.spines.values():
        spine.set_color("#334155")
    ax.legend(loc="upper right", frameon=False, ncol=2)
    fig.tight_layout()
    fig.savefig(path, facecolor=fig.get_facecolor(), bbox_inches="tight")
    plt.close(fig)


make_chart(OUT / "quantum-preview-buy.png", 1)
make_chart(OUT / "quantum-preview-sell.png", -1)
print("created", OUT / "quantum-preview-buy.png")
print("created", OUT / "quantum-preview-sell.png")
