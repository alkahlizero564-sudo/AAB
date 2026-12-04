#!/usr/bin/env python3
"""Predefined filter tests on strong (>=3-touch) LO sweep signals.

Binance BTCUSDT 4h, entry next bar open, wick stop +0.20 ATR, fixed 3R exit,
stop-first OHLC, 10bp cost sensitivity. Results split into development (2021-24)
and later holdout (2025-12/04/2026). This tests signal filtering only; no real orders.
"""
import csv, json, importlib.util
from pathlib import Path
from datetime import datetime, timezone
import numpy as np
import pandas as pd
ROOT=Path(__file__).resolve().parent
OUT=ROOT/'results'; OUT.mkdir(exist_ok=True)
spec=importlib.util.spec_from_file_location('lo',ROOT/'backtest_lo.py')
lo=importlib.util.module_from_spec(spec); spec.loader.exec_module(lo)
c=lo.load(); atr=lo.atr(c); n=len(c); end=n-2
# EMA 50 and relative volume are calculated from data available at signal close.
# Match lib/analysis/indicators.dart: SMA seed at bar 49, then recursive EMA.
cl=pd.Series([x['c'] for x in c]); ema50=np.full(len(c),np.nan)
if len(c)>=50:
 ema50[49]=cl.iloc[:50].mean(); k=2/51
 for i in range(50,len(c)): ema50[i]=cl.iloc[i]*k+ema50[i-1]*(1-k)
vol=np.array([x['v'] for x in c],float); volma=pd.Series(vol).rolling(20,min_periods=20).mean().to_numpy()

class Pool:
 def __init__(self,side,price,width,idx): self.side=side;self.price=price;self.width=width;self.first=idx;self.last=idx;self.touches=1;self.swept=False
 @property
 def top(self): return self.price+self.width
 @property
 def bottom(self): return self.price-self.width

def raw_events():
 pools=[]; events=[]
 def add_pivot(side,pi,price,tol):
  match=None
  for p in reversed(pools):
   if p.swept or p.side!=side: continue
   if abs(p.price-price)<=max(p.width,tol): match=p; break
  if match is None: pools.append(Pool(side,price,tol,pi))
  else:
   old=match.touches;match.price=(match.price*old+price)/(old+1);match.width=max(match.width,tol);match.last=pi;match.touches+=1
 for i in range(1,end+1):
  swept=[]
  for p in pools:
   if p.swept or p.touches<3: continue
   did=(c[i]['h']>p.top and c[i]['c']<p.price) if p.side>0 else (c[i]['l']<p.bottom and c[i]['c']>p.price)
   if did: p.swept=True;swept.append(p)
  if swept and np.isfinite(atr[i]) and atr[i]>0:
   swept.sort(key=lambda p:(-p.touches,p.width,abs(p.price-(c[i]['h'] if p.side>0 else c[i]['l']))))
   p=swept[0]; d=-p.side
   depth=((c[i]['h']-p.price) if d<0 else (p.price-c[i]['l']))/atr[i]
   stop=(c[i]['l']-atr[i]*.20) if d>0 else (c[i]['h']+atr[i]*.20)
   est_risk=abs(c[i]['c']-stop)/atr[i]
   span=max(c[i]['h']-c[i]['l'],1e-12)
   rv=vol[i]/volma[i] if np.isfinite(volma[i]) and volma[i]>0 else np.nan
   activity=rv if np.isfinite(rv) else span/atr[i]
   actnorm=min(max(activity/2,0),1)
   close_share=min(max((c[i]['c']-c[i]['l'])/span if d>0 else (c[i]['h']-c[i]['c'])/span,0),1)
   body=1 if (c[i]['c']>=c[i]['o'] if d>0 else c[i]['c']<=c[i]['o']) else .65
   absorb=round((.50*close_share+.35*actnorm+.15*body)*100,1)
   time=c[i]['t']
   events.append({'i':i,'time':time,'dir':d,'touches':p.touches,'depth_atr':depth,'risk_atr':est_risk,'rv20':rv,'absorption':absorb,'ema50_aligned':c[i]['c']>=ema50[i] if d>0 else c[i]['c']<=ema50[i],'candle_aligned':c[i]['c']>=c[i]['o'] if d>0 else c[i]['c']<=c[i]['o'],'close':c[i]['c'],'stop':stop})
  pidx=i-3
  if pidx>=3 and np.isfinite(atr[pidx]) and atr[pidx]>0:
   ih=il=True
   for j in range(pidx-3,pidx+4):
    if j==pidx: continue
    if c[j]['h']>=c[pidx]['h']: ih=False
    if c[j]['l']<=c[pidx]['l']: il=False
   tol=max(atr[pidx]*.18,1e-12)
   if ih:add_pivot(1,pidx,c[pidx]['h'],tol)
   if il:add_pivot(-1,pidx,c[pidx]['l'],tol)
 return events

signals=raw_events()
filters={
 'Baseline LO 3+ touches':lambda s:True,
 'Candle direction confirmation':lambda s:s['candle_aligned'],
 'Relative volume >=1.20':lambda s:np.isfinite(s['rv20']) and s['rv20']>=1.20,
 'Absorption >=55%':lambda s:s['absorption']>=55,
 'Absorption >=65%':lambda s:s['absorption']>=65,
 'EMA50 trend alignment':lambda s:s['ema50_aligned'],
 'Sweep depth <=1.5 ATR':lambda s:s['depth_atr']<=1.5,
 'Initial risk 0.30-2.5 ATR':lambda s:.30<=s['risk_atr']<=2.5,
 'Combined: absorption55 + EMA50 + candle confirmation':lambda s:s['absorption']>=55 and s['ema50_aligned'] and s['candle_aligned'],
}

def simulate(candidates):
 ts=[];busy=-1
 for s in sorted(candidates,key=lambda z:z['i']):
  i=s['i'];d=s['dir']
  if i<=busy or i+1>=n: continue
  entry=c[i+1]['o'];stop=s['stop']
  if (d>0 and entry<=stop) or (d<0 and entry>=stop): continue
  risk=abs(entry-stop)
  if risk<=0: continue
  levels={1:entry+d*risk,2:entry+d*2*risk,3:entry+d*3*risk}
  hit={1:False,2:False,3:False};exit_reason='open';exit_i=end;gross=(c[end]['c']-entry)*d/risk
  for j in range(i+1,end+1):
   sh=(c[j]['l']<=stop) if d>0 else (c[j]['h']>=stop)
   if sh: exit_reason='stop';exit_i=j;gross=-1.0;break
   for r,tgt in levels.items():
    th=(c[j]['h']>=tgt) if d>0 else (c[j]['l']<=tgt)
    if th: hit[r]=True
   if hit[3]: exit_reason='3R';exit_i=j;gross=3.0;break
  busy=exit_i
  cost=.001*entry/risk
  ts.append({'time':s['time'].isoformat(),'year':s['time'].year,'dir':'LONG' if d>0 else 'SHORT','entry':entry,'stop':stop,'risk':risk,'exit_time':c[exit_i]['t'].isoformat(),'exit_reason':exit_reason,'gross_R':gross,'net_R_10bp':gross-cost,'tp1_before_stop':int(hit[1]),'tp2_before_stop':int(hit[2]),'tp3_before_stop':int(hit[3]),'touches':s['touches'],'depth_atr':s['depth_atr'],'risk_atr_at_signal':s['risk_atr'],'rv20':s['rv20'],'absorption':s['absorption'],'ema50_aligned':s['ema50_aligned'],'candle_aligned':s['candle_aligned']})
 return ts

def stats(ts):
 closed=[t for t in ts if t['exit_reason']!='open']
 n=len(closed)
 return {'trades':len(ts),'closed':n,'unresolved':len(ts)-n,'TP1_before_stop_pct':round(100*np.mean([t['tp1_before_stop'] for t in closed]),1) if n else None,'TP2_before_stop_pct':round(100*np.mean([t['tp2_before_stop'] for t in closed]),1) if n else None,'TP3_before_stop_pct':round(100*np.mean([t['tp3_before_stop'] for t in closed]),1) if n else None,'mean_gross_R':round(float(np.mean([t['gross_R'] for t in closed]),),4) if n else None,'mean_net_R_10bp':round(float(np.mean([t['net_R_10bp'] for t in closed]),),4) if n else None,'total_net_R_10bp':round(float(sum(t['net_R_10bp'] for t in closed)),2)}

all_trades=[]; result={}
for name,pred in filters.items():
 candidates=[s for s in signals if pred(s)]
 ts=simulate(candidates)
 for t in ts:t['filter']=name
 all_trades.extend(ts)
 dev=[t for t in ts if t['year']<=2024 and t['exit_reason']!='open']
 test=[t for t in ts if t['year']>=2025 and t['exit_reason']!='open']
 result[name]={'all':stats(ts),'development_2021_2024':stats(dev),'holdout_2025_to_2026-12-04':stats(test)}
with (OUT/'lo_filter_test_trades.csv').open('w',newline='') as f:
 fields=list(all_trades[0]);w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n');w.writeheader();w.writerows(all_trades)
manifest={'source':'Binance BTCUSDT spot OHLCV CSV','interval':'4h','start':c[0]['t'].isoformat(),'last_completed_bar_open':c[-2]['t'].isoformat(),'completed_bars':len(c)-1,'development':'signals entered 2021-01-01 through 2024-12-31','holdout':'signals entered 2025-01-01 through 2026-12-04 (partial year)','base':'LO strong pool (>=3 touches), confirmed swing pivots, sweep and close reclaim; existing AAB Python backtest rules reproduced for signal generation','execution':'next-bar open; stop at signal wick +/-0.20 ATR(14); target 3R final exit; 1R/2R/3R milestones; stop-first if stop and target are touched on the same OHLC bar; one open position at a time per filter; skip next-open gaps through stop','cost':'10bp round-trip sensitivity charged as 0.001*entry/risk, not venue-specific commission/slippage','filters_tested':list(filters),'results':result,'limitations':'Single symbol and timeframe, in-sample candidate screening, no statistical significance test, one exchange; holdout is historical only and no live validation. EMA50 results describe historical candidate screening and do not establish profitability of the integrated app implementation.'}
(OUT/'lo_filter_test_summary.json').write_text(json.dumps(manifest,indent=2))
print(json.dumps(manifest,indent=2))
