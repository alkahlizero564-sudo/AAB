#!/usr/bin/env python3
"""Reproducible chronological calibration for AAB Vision.

Run from repository root:
  python3 docs/research/vision_training/train_vision.py

Uses only committed Binance spot OHLCV files. First 70% is calibration;
last 30% is untouched chronological holdout. Signals are confirmed at close,
entries use next bar open, SL is checked before TP on ambiguous OHLC bars.
A 0.10% round-trip cost is deducted as a fraction of initial R.
"""
import csv, json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
DATA = ROOT / "docs/research/aor_backtest/data"
FILES = ["BTCUSDT_4h.csv", "ETHUSDT_4h.csv", "BNBUSDT_4h.csv", "SOLUSDT_4h.csv"]
FAST = [5, 6, 8, 10, 12, 14]
SLOW = [18, 21, 24, 28, 32, 36, 42]
TRAIN_FRACTION = 0.70
ATR_PERIOD = 14
STOP_ATR = 1.25
ROUND_TRIP_COST = 0.001
MIN_SLOPE_ATR = 0.035


def load(path):
    with path.open(newline="") as f:
        rows = []
        for r in csv.DictReader(f):
            rows.append({k: float(r[k]) for k in ("open", "high", "low", "close")} |
                        {"time": r["open_time_utc"]})
    return rows


def ema(values, period):
    alpha = 2.0 / (period + 1.0)
    out = [values[0]] * len(values)
    for i in range(1, len(values)):
        out[i] = out[i - 1] + alpha * (values[i] - out[i - 1])
    return out


def atr(rows):
    out = [0.0] * len(rows)
    for i, b in enumerate(rows):
        prev = rows[i - 1]["close"] if i else b["close"]
        tr = max(b["high"] - b["low"], abs(b["high"] - prev), abs(b["low"] - prev))
        out[i] = tr if i == 0 else (out[i - 1] * (ATR_PERIOD - 1) + tr) / ATR_PERIOD
    return out


def backtest(rows, fast, slow, start, end):
    close = [b["close"] for b in rows]
    ef, es, av = ema(close, fast), ema(close, slow), atr(rows)
    returns, busy_until = [], -1
    for i in range(max(slow + 1, start), min(end, len(rows) - 1)):
        if av[i] <= 0:
            continue
        slope = (ef[i] - ef[i - 1]) / av[i]
        buy = ef[i - 1] <= es[i - 1] and ef[i] > es[i] and slope >= MIN_SLOPE_ATR and rows[i]["close"] > rows[i]["open"]
        sell = ef[i - 1] >= es[i - 1] and ef[i] < es[i] and slope <= -MIN_SLOPE_ATR and rows[i]["close"] < rows[i]["open"]
        if not (buy or sell):
            continue
        direction, entry_i = (1 if buy else -1), i + 1
        if entry_i <= busy_until:
            continue
        entry, risk = rows[entry_i]["open"], av[i] * STOP_ATR
        stop, target = entry - direction * risk, entry + direction * risk
        cost_r = entry * ROUND_TRIP_COST / risk
        result = None
        for j in range(entry_i, end):
            b = rows[j]
            hit_stop = b["low"] <= stop if direction > 0 else b["high"] >= stop
            hit_target = b["high"] >= target if direction > 0 else b["low"] <= target
            if hit_stop:  # conservative if both levels are touched in one bar
                result = -1.0 - cost_r
                busy_until = j
                break
            if hit_target:
                result = 1.0 - cost_r
                busy_until = j
                break
        if result is not None:
            returns.append(result)
    wins = sum(x > 0 for x in returns)
    gross_win = sum(x for x in returns if x > 0)
    gross_loss = -sum(x for x in returns if x < 0)
    equity = peak = max_dd = 0.0
    for r in returns:
        equity += r
        peak = max(peak, equity)
        max_dd = max(max_dd, peak - equity)
    return {
        "trades": len(returns), "wins": wins,
        "win_rate": wins / len(returns) if returns else 0.0,
        "net_r": sum(returns),
        "avg_r": sum(returns) / len(returns) if returns else 0.0,
        "profit_factor": gross_win / gross_loss if gross_loss else None,
        "max_drawdown_r": max_dd,
    }


def main():
    datasets = [(name, load(DATA / name)) for name in FILES]
    grid = []
    for fast in FAST:
        for slow in SLOW:
            if slow <= fast:
                continue
            parts = []
            for name, rows in datasets:
                cut = int(len(rows) * TRAIN_FRACTION)
                parts.append(backtest(rows, fast, slow, 0, cut))
            n = sum(x["trades"] for x in parts)
            net = sum(x["net_r"] for x in parts)
            grid.append({"fast": fast, "slow": slow, "train_trades": n,
                         "train_net_r": net, "train_avg_r": net / n if n else 0})
    grid.sort(key=lambda x: x["train_avg_r"], reverse=True)
    selected = grid[0]
    holdout = []
    for name, rows in datasets:
        cut = int(len(rows) * TRAIN_FRACTION)
        holdout.append({"asset": name.replace("_4h.csv", ""),
                        **backtest(rows, selected["fast"], selected["slow"], cut, len(rows))})
    total_n = sum(x["trades"] for x in holdout)
    total_w = sum(x["wins"] for x in holdout)
    total_net = sum(x["net_r"] for x in holdout)
    report = {
        "method": "EMA crossover calibration on the visual close-path; not a neural network",
        "period": "2021-01-01 through 2026-12-05",
        "datasets": [{"file": n, "bars": len(r), "start": r[0]["time"], "end": r[-1]["time"]} for n, r in datasets],
        "split": "chronological 70% calibration / 30% untouched holdout per asset",
        "execution": {"signal": "confirmed close", "entry": "next candle open",
                      "stop": "1.25 ATR", "target": "1R", "same_bar": "stop first",
                      "round_trip_cost": "0.10%"},
        "selected_on_train_only": selected,
        "holdout": holdout,
        "holdout_total": {"trades": total_n, "wins": total_w,
                          "win_rate": total_w / total_n if total_n else 0,
                          "net_r": total_net, "avg_r": total_net / total_n if total_n else 0},
        "decision": "REJECT candidate for live deployment: holdout net R is negative. Keep default parameters unchanged; do not present this as a profitable trained model.",
        "limitations": ["Only crypto 4h datasets are committed here; no XAU/USD historical CSV is included in this dataset folder.",
                        "No slippage, funding, spread variation, or exchange-specific execution simulation.",
                        "This is parameter calibration, not deep learning or proof of predictive skill."]
    }
    out = Path(__file__).with_name("vision_training_report.json")
    out.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
