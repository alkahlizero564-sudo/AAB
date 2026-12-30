# King Adaptive Regime Gate Evaluation (Real Dart Pipeline)

Tested on 4 Binance 4h spot datasets (`BTCUSDT`, `ETHUSDT`, `SOLUSDT`, `BNBUSDT`, ~12,990 bars each, 2021–2026) with strict In-Sample (first 60%) / Out-of-Sample (last 40%) split using the exact app pipeline (`buildForecast` → `buildAlka` → `buildZeroOne` → `combineAll('Mp')` → `buildSm` → `buildKm` → `buildStar` → `buildKing`).

| Filter | IS WR% | IS SumR (N) | OOS WR% | OOS SumR (N) | OOS AvgR |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `0_MP_All` (no King) | 54.3% | +70.0R (1020) | 55.0% | +87.0R (640) | +0.136R |
| `1_King_30` (Previous default) | 60.6% | +56.0R (287) | 55.0% | +25.0R (149) | +0.168R |
| **`7_King_30_Gate(ADX<20->7%)`** | **62.4%** | **+45.0R (205)** | **58.7%** | **+29.5R (104)** | **+0.284R** |
| `4_King_30 + ADX>=20` | 64.5% | +48.0R (186) | 58.9% | +29.0R (95) | +0.305R |
| `5_King_30 + EMA200` | 62.3% | +37.5R (146) | 64.5% | +25.5R (76) | +0.336R |
| `3_King_30 + W_Align` | 61.3% | +29.5R (142) | 59.3% | +22.0R (81) | +0.272R |
| `6_King_30 + W + Near` | 66.0% | +17.5R (53) | 61.3% | +14.5R (31) | +0.468R |
| `9_King_15` | 61.7% | +33.0R (133) | 52.4% | +5.5R (63) | +0.087R |
| `12_King_15 + ADX>=20` | 64.6% | +23.5R (82) | 60.0% | +10.0R (30) | +0.333R |

## Conclusion

Enabling `regimeGate: true` by default in `buildKing()` (when `ADX < 20`, require `kingQ93` / top 7%):
- Lifts `OOS AvgR` from `+0.168R` to **`+0.284R`** (+69% expectancy per trade).
- Lifts total `OOS SumR` from `+25.0R` to **`+29.5R`** with **30% fewer trades** (`149` → `104`).
- Lifts win rate in both `IS` (`60.6%` → `62.4%`) and `OOS` (`55.0%` → `58.7%`).
