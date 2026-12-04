#!/usr/bin/env python3
"""Common-exit comparison of LO and disclosed TradingView liquidity signals.

Signals are independently tested. All use entry at the next bar open, initial
stop beyond signal wick by 0.20 ATR, fixed 2R final target,
stop-first OHLC resolution, and 10bp round-trip cost sensitivity. External scripts
are approximations from public descriptions; this does not execute Pine code.
"""
import csv, json, math
from pathlib import Path
import pandas as pd
import numpy as np

ROOT=Path(__file__).resolve().parent
DATA=ROOT/'BTCUSDT_4h_binance_spot.csv'
OUT=ROOT/'results'

df=pd.read_csv(DATA).iloc[:-1].copy() # exclude still-forming final candle
for col in ['open','high','low','close','volume']: df[col]=df[col].astype(float)
N=len(df)
h,l,c,o,v=[df[x].to_numpy() for x in ['high','low','close','open','volume']]
# Wilder ATR(14), Pine ta.atr equivalent after seed
tr=np.zeros(N); tr[1:]=np.maximum(h[1:]-l[1:],np.maximum(np.abs(h[1:]-c[:-1]),np.abs(l[1:]-c[:-1])))
atr=np.full(N,np.nan)
if N>14:
 atr[14]=tr[1:15].mean()
 for i in range(15,N): atr[i]=(atr[i-1]*13+tr[i])/14
atr=np.where(np.isfinite(atr),atr,np.maximum(h-l,1e-9))
volma=pd.Series(v).rolling(20,min_periods=20).mean().to_numpy()
ema50=pd.Series(c).ewm(span=50,adjust=False).mean().to_numpy()

# Confirmed pivot points; return a pivot only once right-hand confirmation bars exist.
def pivots(k):
 ph=np.zeros(N,dtype=bool); pl=np.zeros(N,dtype=bool)
 for i in range(2*k,N):
  p=i-k
  if all(h[p]>h[j] for j in range(p-k,p+k+1) if j!=p): ph[i]=True
  if all(l[p]<l[j] for j in range(p-k,p+k+1) if j!=p): pl[i]=True
 return ph,pl

# Generic confirmed pivot pool model, based only on bars available at each point.
def pivot_signals(k, width_atr, merge, flavor):
 ph,pl=pivots(k); pools=[]; signals=[]
 for i in range(max(k*2,20),N):
  cand=[]
  # sweep existing pools before adding the pivot confirmed on this bar
  for p in pools[:]:
   side,level,width,touches=p
   if flavor=='phen':
    outer=width*.65
    broken=(c[i]>level+outer or h[i]>level+2*atr[i]) if side==1 else (c[i]<level-outer or l[i]<level-2*atr[i])
    swept=(h[i]>level and c[i]<=level) if side==1 else (l[i]<level and c[i]>=level)
   else:
    broken=(c[i]>level+width) if side==1 else (c[i]<level-width)
    swept=(h[i]>level+width and c[i]<level) if side==1 else (l[i]<level-width and c[i]>level)
   if broken:
    pools.remove(p); continue
   if swept:
    depth=((h[i]-level) if side==1 else (level-l[i]))/atr[i]
    direction=-side
    score=1
    if flavor=='phen':
     span=max(h[i]-l[i],1e-9); activity=v[i]/volma[i] if np.isfinite(volma[i]) and volma[i]>0 else span/atr[i]
     actnorm=min(max(activity/2,0),1)
     close_share=min(max((c[i]-l[i])/span if direction==1 else (h[i]-c[i])/span,0),1)
     body=1 if (c[i]>=o[i] if direction==1 else c[i]<=o[i]) else .65
     absorb=round((.5*close_share+.35*actnorm+.15*body)*100,1)
     move=(c[i]-c[i-5])/atr[i] if i>=5 else 0
     crash=(move < -3.6 and c[i]<o[i]) if direction==1 else (move>3.6 and c[i]>o[i])
     if depth>1.5 or absorb<55 or crash:
      pools.remove(p); continue
     score=absorb
    signals.append({'i':i,'dir':direction,'name':flavor,'pool':level,'touches':touches,'score':score})
   # swept or rejected pools are retired; first event only
   if any(s['i']==i and s.get('pool')==level for s in signals):
    if p in pools: pools.remove(p)
  # pivot becomes known at current close; Pine default lookback 10.
  pidx=i-k; tol=atr[i]*width_atr
  for side,found,price in [(1,ph[i],h[pidx]),(-1,pl[i],l[pidx])]:
   if not found: continue
   # ignore pools already structurally broken through during confirmation bars
   if side==1 and any(c[j]>price+tol*.65 for j in range(pidx+1,i+1)): continue
   if side==-1 and any(c[j]<price-tol*.65 for j in range(pidx+1,i+1)): continue
   match=None
   if merge:
    for q in pools[::-1]:
     if q[0]==side and abs(q[1]-price)<=max(q[2],tol): match=q; break
   if match:
    old=match[3]; new=(side,(match[1]*old+price)/(old+1),max(match[2],tol),old+1); pools[pools.index(match)]=new
   else: pools.append([side,price,tol,1])
   if flavor=='phen':
    same=[q for q in pools if q[0]==side]
    if len(same)>8: pools.remove(same[0])
 return signals

# LO as currently intended: its local implementation and current 3-touch requirement.
import importlib.util
spec=importlib.util.spec_from_file_location('lo',ROOT/'backtest_lo.py'); lo=importlib.util.module_from_spec(spec); spec.loader.exec_module(lo)
raw=[dict(t=pd.Timestamp(x['open_time_utc']),o=x['open'],h=x['high'],l=x['low'],c=x['close'],v=x['volume']) for x in df.to_dict('records')]
lo_trades=lo.run(raw,atr,('LO strong 3-touch',2.0,None),3,2)
lo_sig=[{'i':t['i'],'dir':t['dir'],'name':'LO','pool':t['swept_pool'],'touches':t['pool_touches'],'score':None} for t in lo_trades]

# Metrify: published pool-sweep rule; clustering and scoring/displacement are omitted.
metrify=pivot_signals(10,.18,True,'metrify')
# PhenLabs: fixed Balanced 55% profile (NOT full-chart Auto-Optimize); public pivot/sweep/absorption rules.
phen=pivot_signals(10,.35,False,'phen')
# Thomas proxy: previous 20-bar extrema, failed break/re-entry and same-direction candle.
thomas=[]
for i in range(21,N):
 prev_hi=np.max(h[i-20:i]); prev_lo=np.min(l[i-20:i])
 if h[i]>prev_hi and c[i]<prev_hi and c[i]<o[i]: thomas.append({'i':i,'dir':-1,'name':'thomas','pool':prev_hi,'touches':1,'score':None})
 if l[i]<prev_lo and c[i]>prev_lo and c[i]>o[i]: thomas.append({'i':i,'dir':1,'name':'thomas','pool':prev_lo,'touches':1,'score':None})

# Common exit: signal close, stop beyond same signal bar's wick + 0.20 ATR, TP=2R.
def evaluate(signals):
 trades=[]; busy_until=-1
 for s in sorted(signals,key=lambda z:z['i']):
  i=s['i']; d=s['dir']
  if i<=busy_until: continue
  if i+1>=N: continue
  entry=o[i+1]
  stop=l[i]-.2*atr[i] if d==1 else h[i]+.2*atr[i]
  risk=abs(entry-stop)
  if risk<=0 or (d==1 and entry<=stop) or (d==-1 and entry>=stop): continue
  target=entry+d*2*risk
  hit1=hit2=False; result=None; exit_i=None
  for j in range(i+1,N):
   sh=(l[j]<=stop) if d==1 else (h[j]>=stop)
   th=(h[j]>=target) if d==1 else (l[j]<=target)
   if sh: result=-1.; exit_i=j; break
   if th: result=2.; exit_i=j; break
   if not hit1 and ((h[j]>=entry+risk) if d==1 else (l[j]<=entry-risk)): hit1=True
   if not hit2 and ((h[j]>=entry+2*risk) if d==1 else (l[j]<=entry-2*risk)): hit2=True
  if result is None:
   result=(c[-1]-entry)*d/risk; exit_i=N-1
  busy_until=exit_i
  fee=.001*entry/risk
  trades.append({'name':s['name'],'time':df.iloc[i]['open_time_utc'],'dir':'LONG' if d==1 else 'SHORT','entry':entry,'stop':stop,'target_2R':target,'risk':risk,'exit_time':df.iloc[exit_i]['open_time_utc'],'exit_reason':'stop' if result==-1 else ('2R' if result==2 else 'open_mtm'),'gross_R':result,'net_R_10bp':result-fee,'tp1_before_stop':int(hit1 or result==2),'tp2_before_stop':int(hit2 or result==2),'signal_score':s.get('score'),'pool_touches':s.get('touches')})
 return trades

all_sigs={'LO':lo_sig,'PhenLabs Balanced fixed proxy':phen,'Metrify raw-sweep proxy':metrify,'Thomas 20-bar proxy':thomas}
trades=[]; summaries={}
for name,signals in all_sigs.items():
 ts=evaluate(signals); trades.extend(ts); resolved=[t for t in ts if t['exit_reason']!='open_mtm']
 wins=[t for t in resolved if t['gross_R']>0]
 summaries[name]={'signals_tested':len(ts),'closed':len(resolved),'open_marked_to_market':len(ts)-len(resolved),'tp1_before_stop_pct':round(100*np.mean([t['tp1_before_stop'] for t in resolved]),1) if resolved else None,'tp2_before_stop_pct':round(100*np.mean([t['tp2_before_stop'] for t in resolved]),1) if resolved else None,'win_rate_2R_pct':round(100*len(wins)/len(resolved),1) if resolved else None,'mean_gross_R':round(float(np.mean([t['gross_R'] for t in resolved])),4) if resolved else None,'total_gross_R':round(float(sum(t['gross_R'] for t in resolved)),2),'mean_net_R_10bp':round(float(np.mean([t['net_R_10bp'] for t in resolved])),4) if resolved else None,'total_net_R_10bp':round(float(sum(t['net_R_10bp'] for t in resolved)),2)}
OUT.mkdir(parents=True,exist_ok=True)
with (OUT/'indicator_comparison_trades.csv').open('w',newline='') as f:
 fields=list(trades[0]); w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n'); w.writeheader(); w.writerows(trades)
manifest={'data':'Binance spot BTCUSDT 4h CSV already in repository','sample_start':df.iloc[0]['open_time_utc'],'last_completed_bar_open':df.iloc[-1]['open_time_utc'],'bars':N,'rules':'Common hypothetical exit for all signals: entry at next bar open after signal; initial stop signal wick +/-0.20 ATR(14); one full exit at fixed 2R; stop-first on same-bar ambiguity; 10bp round-trip cost sensitivity. One position at a time within each method; signals while a prior common-policy position is open are ignored. Open positions marked to market and excluded from closed-trade summary. Signals with next-open gaps through the stop are skipped.','source_fidelity':{'LO':'local Python reimplementation of app logic, strong >=3 touches','PhenLabs Balanced fixed proxy':'public Pine source formulas and public settings; fixed Balanced (55%) rather than default Auto-Optimize; no magnet TP3 and common 2R exit','Metrify raw-sweep proxy':'public sweep description; pivot pools, merge width and scoring/displacement are approximated/disabled; indicator itself does not prescribe a complete trade plan','Thomas 20-bar proxy':'public sweep description approximated using prior 20-bar high/low, same-color candle; exact Pine defaults unverified'},'results':summaries}
(OUT/'indicator_comparison_summary.json').write_text(json.dumps(manifest,indent=2))
print(json.dumps(manifest,indent=2))
