# TradingView liquidity-indicator references

## Liquidity Sweep Reversal & Targets [PhenLabs]
URL: https://www.tradingview.com/script/7mxRuhHJ-Liquidity-Sweep-Reversal-Targets-PhenLabs/

Public TradingView page, opened 2026-12-04. Its public description presents a closed-bar sweep-and-reclaim signal, strong/weak sweep filtering, BUY/SELL callouts, and a compact trade plan with Entry, Stop, TP1/TP2/TP3. It describes target levels as 1R, 2R and 3R, with an optional TP3 liquidity-pool target; it also describes moving stop to break-even after TP1 and stop-first handling when OHLC touches both stop and target. These are claims/settings in the public description, not independent evidence of profitability. The app adaptation must implement its own disclosed rules and must not copy protected source code.

## Liquidity Pools + Sweep Signals [Metrify]
URL: https://www.tradingview.com/script/efvmmnp2-Liquidity-Pools-Sweep-Signals-Metrify/

Public page opened 2026-12-04. Describes pivot-derived buy-side/sell-side pools with states (active, swept, ended). A sweep is wick beyond a pool boundary followed by a close back across its midpoint; optional displacement confirmation delays signals until follow-through and minimum ATR body size. The example prominently visualizes the pools, so it is useful as a contrast: LO can keep this kind of level logic internal without exposing the pool map.

## Liquidity Trap Radar PRO [Thomas]
URL: https://www.tradingview.com/script/YWm9c8oE-Liquidity-Trap-Radar-PRO-Thomas/

Public page opened 2026-12-04. Describes closed-bar failed-breakout traps around prior highs/lows, optional EMA and relative-volume confirmation, and ATR-based stop buffers. The indicator description specifies BUY/SELL signals and TP1/TP2 based on configurable R multiples. These are publisher-described features, not independently verified performance. Useful presentation lesson: show selective signal callouts and a clear target ladder while treating levels as analytical references, not executed fills.

## Cross-reference takeaway
Across the inspected pages, pool zones are one possible analysis layer, while user-facing overlays may instead prioritize sparse direction labels and a small active trade plan. For AAB LO, keep pool identification and sweep rules as internal signal logic; plot only green BUY, red SELL, yellow TP labels, with no pool rectangles/map. Preserve closed-candle confirmation and explicitly document target math and OHLC ambiguity. TradingView descriptions and screenshots do not establish profitability.
