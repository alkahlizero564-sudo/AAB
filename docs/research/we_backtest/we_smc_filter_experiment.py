#!/usr/bin/env python3
"""Exploratory, causal comparisons of WE with operational SMC/ICT-style filters.

These are explicit OHLCV proxies, not canonical or complete definitions of SMC/ICT.
All events use current or prior bars only. WE signals form at close t and the
long/flat simulation changes exposure at open t+1. This Python port is not a
Dart runtime test and the results are hypothetical.
"""
from __future__ import annotations
import importlib.util
import os
import numpy as np
import pandas as pd

ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data')
OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT']
FEE_PER_SIDE=0.0005
SPLIT_FRAC=0.70
SWING_LOOKBACK=20
EVENT_AGE=2
HORIZONS=(6,12)  # 24h and 48h on 4h bars

spec=importlib.util.spec_from_file_location('we_port',os.path.join(OUT,'we_score_gate_experiment.py'))
we=importlib.util.module_from_spec(spec)
spec.loader.exec_module(we)


def event_arrays(frame, lookback=SWING_LOOKBACK):
    h=frame.high.to_numpy(float); l=frame.low.to_numpy(float); c=frame.close.to_numpy(float)
    prior_high=pd.Series(h).shift(1).rolling(lookback,min_periods=lookback).max().to_numpy()
    prior_low=pd.Series(l).shift(1).rolling(lookback,min_periods=lookback).min().to_numpy()
    bos_up=c>prior_high; bos_down=c<prior_low
    sweep_up=(l<prior_low)&(c>prior_low)
    sweep_down=(h>prior_high)&(c<prior_high)
    fvg_up=np.zeros(len(c),bool); fvg_down=np.zeros(len(c),bool)
    fvg_up[2:]=l[2:]>h[:-2]
    fvg_down[2:]=h[2:]<l[:-2]
    return {'bos':(bos_up,bos_down),'sweep':(sweep_up,sweep_down),'fvg':(fvg_up,fvg_down)}


def recent(events, i, age=EVENT_AGE):
    start=max(0,i-age)
    return bool(np.any(events[start:i+1]))


def variants(frame, raw_bull, raw_sig):
    ev=event_arrays(frame)
    specs={
      'WE_band1.3':(),
      'WE+BOS20':('bos',),
      'WE+sweep20':('sweep',),
      'WE+FVG':('fvg',),
      'WE+BOS20+FVG':('bos','fvg'),
      'WE+sweep20+FVG':('sweep','fvg'),
      'WE+BOS20+sweep20+FVG':('bos','sweep','fvg'),
    }
    out={}
    for name,filters in specs.items():
        bull=np.ones(len(raw_bull),bool)
        state=1 if raw_bull[20] else -1
        bull[:21]=state==1
        accepted=np.zeros(len(raw_sig),int)
        for i in range(21,len(raw_sig)):
            s=int(raw_sig[i])
            if s:
                okay=True
                for key in filters:
                    side=0 if s>0 else 1
                    if not recent(ev[key][side],i):
                        okay=False;break
                if okay and s!=state:
                    state=s;accepted[i]=s
            bull[i]=state==1
        out[name]=(bull,accepted)
    return out


def signal_metrics(frame, accepted, start, end, horizon, fee=FEE_PER_SIDE):
    o=frame.open.to_numpy(float); n=len(o); outcomes=[]
    for i in range(start,end):
        s=int(accepted[i]); entry_idx=i+1; exit_idx=entry_idx+horizon
        if s==0 or exit_idx>=n:continue
        r=s*(o[exit_idx]/o[entry_idx]-1.0)-2*fee
        outcomes.append(r)
    if not outcomes:return {'count':0,'win_rate':np.nan,'mean_bp':np.nan}
    x=np.asarray(outcomes)
    return {'count':len(x),'win_rate':float(np.mean(x>0)),'mean_bp':float(np.mean(x)*10000)}


def main():
    candidates=[]
    for asset in ASSETS:
        path=os.path.join(DATA,asset+'_4h.csv')
        if not os.path.exists(path):continue
        frame=pd.read_csv(path); n=len(frame); split=int(n*SPLIT_FRAC)
        _,_,raw_bull,raw_sig=we.compute_loaded(frame,None,1.3)
        for name,(bull,accepted) in variants(frame,raw_bull,raw_sig).items():
            is_m=we.window_metrics(frame,bull,40,split)
            oos_m=we.window_metrics(frame,bull,split,n)
            oos_2x=we.window_metrics(frame,bull,split,n,fee=0.001)
            sm6=signal_metrics(frame,accepted,split,n,6)
            sm12=signal_metrics(frame,accepted,split,n,12)
            candidates.append({
              'asset':asset,'candidate':name,
              'is_return':is_m['return'],'is_sharpe':is_m['sharpe'],'is_mdd':is_m['max_dd'],'is_flips':is_m['transitions'],
              'oos_return':oos_m['return'],'oos_sharpe':oos_m['sharpe'],'oos_mdd':oos_m['max_dd'],'oos_flips':oos_m['transitions'],
              'oos_return_fee10bp':oos_2x['return'],
              'oos_signals':sm6['count'],'oos_win24h':sm6['win_rate'],'oos_mean24h_bp':sm6['mean_bp'],
              'oos_win48h':sm12['win_rate'],'oos_mean48h_bp':sm12['mean_bp'],
            })
    result=pd.DataFrame(candidates)
    path=os.path.join(OUT,'we_smc_filter_grid.csv')
    result.to_csv(path,index=False)
    fields=['is_return','is_sharpe','oos_return','oos_sharpe','oos_mdd','oos_flips','oos_return_fee10bp','oos_signals','oos_win24h','oos_mean24h_bp','oos_win48h','oos_mean48h_bp']
    print('MEAN BY CANDIDATE (equal-weight mean of four assets; not a pooled portfolio)')
    print(result.groupby('candidate')[fields].mean().round(4).to_string())
    print('\nPER-ASSET OOS')
    print(result[['asset','candidate','oos_return','oos_sharpe','oos_mdd','oos_flips','oos_return_fee10bp','oos_signals','oos_win24h','oos_win48h']].to_string(index=False))
    print(f'\nSaved: {path}')
    print(f'Data: Binance Spot OHLCV, 4h, 2021-01-01 to 2026-12-05; chronological IS/OOS={SPLIT_FRAC:.0%}/{1-SPLIT_FRAC:.0%}.')
    print('Filters are evaluated at close using current/prior bars; fills at next open; long/flat; 5 bp each side, plus 10 bp stress.')

if __name__=='__main__':
    main()
