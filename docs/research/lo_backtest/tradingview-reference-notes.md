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


## Further PhenLabs details inspected for backtest planning
The opened TradingView description and source tab identify Pine Script v6 and show that the indicator is open-source under Mozilla Public License 2.0. The public page states default swing liquidity lookback 10 (range 3–50), defense-zone thickness 0.35 ATR, and default Absorption Filter Mode “Auto-Optimize (Best Chart Win Rate).” It describes a profile tournament that selects the profile with the highest closed-bar TP1+ win rate on the active chart history, so this default must not be treated as a clean point-in-time out-of-sample strategy selection. The page also states entry at signal-bar close, stop buffer ATR(14)×0.20, TP1/TP2/TP3 at 1R/2R/3R, TP3 can snap to a qualifying opposing pool 2.2R–4.5R away, and the stop moves to breakeven after TP1 by default. These are publisher descriptions, not independently verified performance. URL: https://www.tradingview.com/script/7mxRuhHJ-Liquidity-Sweep-Reversal-Targets-PhenLabs/.


## Verified public descriptions and comparison implementation notes
Fetched and read the public pages for all three TradingView scripts on 2026-12-04. PhenLabs publicly describes Pine v6, confirmed pivot pools (default lookback 10), zone thickness 0.35 ATR, sweep/reclaim, an absorption formula combining wick-close share, relative activity and candle-body direction, and a fixed Balanced profile threshold of 55%. Its default Auto-Optimize uses the best full-history closed-bar TP1+ win rate from multiple profiles; the comparison deliberately did not use that adaptive setting. Public page: https://www.tradingview.com/script/7mxRuhHJ-Liquidity-Sweep-Reversal-Targets-PhenLabs/.

Metrify publicly defines a sweep as crossing the pool boundary then closing through the pool midpoint; optional scoring and displacement confirmation are described, but the page presents the indicator as a pool/sweep canvas and manual decision aid, not as a full executable strategy with prescribed entry, stop, and exit. Public page: https://www.tradingview.com/script/efvmmnp2-Liquidity-Pools-Sweep-Signals-Metrify/.

Thomas publicly describes a failed breakout beyond a previous high/low, close back inside, bullish/bearish candle confirmation, optional EMA/relative-volume filters, signal cooldown, ATR-buffered wick stop, and configurable TP1/TP2 R-multiples. Exact defaults for the signal lookback were not verified from the page/source. Public page: https://www.tradingview.com/script/YWm9c8oE-Liquidity-Trap-Radar-PRO-Thomas/.

For the report's common-exit test, LO was reconstructed from the repository's existing Python implementation using the strong 3-touch entry option. PhenLabs used a fixed Balanced 55% profile rather than the full-history optimizer, with public sweep/absorption logic reconstructed. Metrify used a simplified pivot-pool sweep proxy without optional score/displacement. Thomas used a 20-bar prior-extreme failed-break proxy with candle-direction confirmation; 20 bars is an explicit test choice, not a verified default. All methods used one common next-bar-open entry, 0.20 ATR wick buffer, fixed 2R exit and stop-first OHLC handling, with 10bp cost sensitivity. Full definitions, data file, script and trades are under `docs/research/lo_backtest/`.
