#!/usr/bin/env python3
"""Fixed-hypothesis refinements of the squeeze -> breakout family.
No threshold grid search. The 70/30 chronological split and OHLCV execution
conventions match prior WE research for comparability; the later slice has
already been inspected in earlier rounds, so this is screening, not a fresh
independent confirmation. Entries are close-confirmed, filled at next open.
"""
from __future__ import annotations
import os, math, importlib.util
import numpy as np
import pandas as pd
ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data');OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT'];FEE=.0005;SPLIT=.70;BARS_YEAR=2190;WARMUP=60
spec=importlib.util.spec_from_file_location('we_v3',os.path.join(OUT,'we_v3_market_families.py'))
base=importlib.util.module_from_spec(spec);spec.loader.exec_module(base)

def build_candidates(f):
    o=f.open.astype(float);h=f.high.astype(float);l=f.low.astype(float);c=f.close.astype(float);v=f.volume.astype(float);n=len(f)
    prev=c.shift(1);tr=pd.concat([(h-l).abs(),(h-prev).abs(),(l-prev).abs()],axis=1).max(axis=1)
    atr14=base.rma(tr,14);atr50=base.rma(tr,50)
    ema10=c.ewm(span=10,adjust=False,min_periods=10).mean();ema20=c.ewm(span=20,adjust=False,min_periods=20).mean();ema50=c.ewm(span=50,adjust=False,min_periods=50).mean()
    bbmid=c.rolling(20,min_periods=20).mean();bbsd=c.rolling(20,min_periods=20).std(ddof=0)
    squeeze=(4*bbsd)<(3*atr14)
    release=(~squeeze)&squeeze.shift(1,fill_value=False)
    release_mem=(~squeeze)&squeeze.shift(1,fill_value=False).rolling(3,min_periods=1).max().fillna(False).astype(bool)
    high20=h.rolling(20,min_periods=20).max().shift(1);high30=h.rolling(30,min_periods=30).max().shift(1)
    breakout20=c>high20;breakout30=c>high30
    med_incl=v.rolling(20,min_periods=20).median();med_prev=med_incl.shift(1)
    rv_incl=v/med_incl.replace(0,np.nan);rv_prev=v/med_prev.replace(0,np.nan)
    close_loc=((c-l)/(h-l).replace(0,np.nan)).fillna(.5)
    # Chaikin money-flow validation filter, still based only on candle-level volume.
    mfm=((2*c-h-l)/(h-l).replace(0,np.nan)).fillna(0.)
    cmf=(mfm*v).rolling(20,min_periods=20).sum()/v.rolling(20,min_periods=20).sum().replace(0,np.nan)
    # Common historical baseline from previous experiment.
    entries={
        'SQUEEZE_BASE':release&breakout20&(rv_incl>=1.20),
        'MEMORY_3BARS':release_mem&breakout20&(rv_prev>=1.10),
        'PRIOR_VOLUME_MEDIAN':release&breakout20&(rv_prev>=1.15),
        'CLOSE_NEAR_HIGH':release&breakout20&(rv_prev>=1.15)&(close_loc>=.75),
        'EMA50_TREND_FILTER':release&breakout20&(rv_prev>=1.10)&(c>ema50)&(ema20>ema20.shift(3)),
        'ATR_EXPANSION_FILTER':release&breakout20&(rv_prev>=1.10)&((atr14/atr50)>=1.05),
        'TWO_CLOSE_CONFIRM':release_mem&breakout20&(c.shift(1)>high20.shift(1))&(rv_prev>=1.0),
        'DONCHIAN30':release_mem&breakout30&(rv_prev>=1.0),
        'CMF_CONFIRM':release&breakout20&(rv_prev>=1.10)&(cmf>.05),
    }
    exit20=(c<ema20).fillna(False).to_numpy()
    return entries, {'high':h.to_numpy(float),'close':c.to_numpy(float),'atr':atr14.to_numpy(float),'ema20_exit':exit20}

def stateful(entry,exit_,data,trail_atr=None):
    n=len(entry);state=False;bull=np.zeros(n,bool);highest=-np.inf;atr=data['atr'];hi=data['high'];cl=data['close']
    for i in range(n):
        if state:
            if trail_atr is not None:
                highest=max(highest,hi[i])
                stop=highest-trail_atr*atr[i] if np.isfinite(atr[i]) else -np.inf
                stopped=cl[i]<stop
            else:stopped=False
            if bool(exit_[i]) or stopped:state=False;highest=-np.inf
        elif bool(entry[i]):state=True;highest=hi[i]
        bull[i]=state
    return bull

def main():
    rows=[]
    for asset in ASSETS:
        f=pd.read_csv(os.path.join(DATA,asset+'_4h.csv'));n=len(f);split=int(n*SPLIT)
        entries,data=build_candidates(f)
        models={}
        for name,e in entries.items():
            # Exit-policy tests retain the identical baseline entry rule.
            if name=='SQUEEZE_BASE':
                models[name]=stateful(e.fillna(False).to_numpy(),data['ema20_exit'],data)
                models['BASE_EMA10_EXIT']=stateful(e.fillna(False).to_numpy(),(f.close.to_numpy(float)<f.close.ewm(span=10,adjust=False,min_periods=10).mean().to_numpy()),data)
                models['BASE_ATR_TRAIL_2P5']=stateful(e.fillna(False).to_numpy(),np.zeros(n,bool),data,trail_atr=2.5)
            else:models[name]=stateful(e.fillna(False).to_numpy(),data['ema20_exit'],data)
        _,_,oldbull,_=base.old.compute_loaded(f,None,1.3)
        models['WE_CURRENT_band1.3']=oldbull
        for name,bull in models.items():
            ins=base.stats(f,bull,WARMUP,split);oos=base.stats(f,bull,split,n);stress=base.stats(f,bull,split,n,.001)
            rows.append({'asset':asset,'variant':name,'is_return':ins['return'],'is_sharpe':ins['sharpe'],'is_mdd':ins['mdd'],'is_turns':ins['turns'],'oos_return':oos['return'],'oos_sharpe':oos['sharpe'],'oos_mdd':oos['mdd'],'oos_turns':oos['turns'],'oos_exposure':oos['exposure'],'oos_fee10bp':stress['return']})
    d=pd.DataFrame(rows);path=os.path.join(OUT,'we_v4_squeeze_refinements.csv');d.to_csv(path,index=False)
    cols=['is_return','is_sharpe','is_mdd','oos_return','oos_sharpe','oos_mdd','oos_turns','oos_exposure','oos_fee10bp']
    print('Equal-weight arithmetic mean of four per-asset metrics (not pooled portfolio).')
    print(d.groupby('variant')[cols].mean().sort_values('is_sharpe',ascending=False).round(4).to_string())
    print('\nPer-asset OOS returns:')
    print(d.pivot(index='variant',columns='asset',values='oos_return').round(4).to_string())
    print(f'\nSaved {path}; rules fixed before test; no parameters adjusted on OOS.')
if __name__=='__main__':main()
