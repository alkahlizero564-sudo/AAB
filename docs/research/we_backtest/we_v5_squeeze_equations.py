#!/usr/bin/env python3
"""New composite equations for squeeze-breakout signal quality.
Weights/thresholds are fixed before evaluation; no OOS tuning. Same four Binance
Spot 4h OHLCV files, 70/30 chronological split, next-open fills, long/flat.
The OOS interval was inspected in prior work; results are exploratory only.
"""
from __future__ import annotations
import os, math, importlib.util
import numpy as np
import pandas as pd
ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data');OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT'];SPLIT=.70;WARMUP=60
spec=importlib.util.spec_from_file_location('we_v4',os.path.join(OUT,'we_v4_squeeze_refinements.py'))
ref=importlib.util.module_from_spec(spec);spec.loader.exec_module(ref)

def tanh_series(x):return np.tanh(np.asarray(x,dtype=float))
def compute(f):
    o=f.open.astype(float);h=f.high.astype(float);l=f.low.astype(float);c=f.close.astype(float);v=f.volume.astype(float);n=len(f)
    prev=c.shift(1);tr=pd.concat([(h-l).abs(),(h-prev).abs(),(l-prev).abs()],axis=1).max(axis=1)
    atr14=ref.base.rma(tr,14);atr50=ref.base.rma(tr,50);ratio=atr14/atr50
    ema20=c.ewm(span=20,adjust=False,min_periods=20).mean();ema50=c.ewm(span=50,adjust=False,min_periods=50).mean()
    bb=c.rolling(20,min_periods=20).std(ddof=0)*4;kc=3*atr14
    squeeze=bb<kc;release=(~squeeze)&squeeze.shift(1,fill_value=False)
    hi20=h.rolling(20,min_periods=20).max().shift(1);base_setup=release&(c>hi20)
    depth=(1-bb/kc.replace(0,np.nan)).clip(0,1).shift(1)
    clv=((2*c-h-l)/(h-l).replace(0,np.nan)).fillna(0.).clip(-1,1)
    close_quality=(clv+1)*.5
    # Robust relative-volume shock vs only prior bars: median and MAD, so current spike is not diluted.
    logv=np.log(v.where(v>0,np.nan));med=logv.shift(1).rolling(30,min_periods=20).median()
    mad=(logv.shift(1)-med).abs().rolling(30,min_periods=20).median()
    volz=((logv-med)/(1.4826*mad.replace(0,np.nan))).replace([np.inf,-np.inf],np.nan).fillna(0.).clip(-4,4)
    vol_score=np.tanh(volz/2);vol_quality=(vol_score+1)*.5
    cmf_num=(((2*c-h-l)/(h-l).replace(0,np.nan)).fillna(0.)*v).rolling(20,min_periods=20).sum()
    cmf_den=v.rolling(20,min_periods=20).sum().replace(0,np.nan);cmf=(cmf_num/cmf_den).fillna(0.).clip(-1,1)
    trend_raw=.60*np.tanh(((ema20-ema50)/atr14.replace(0,np.nan)).fillna(0.))+.40*np.tanh(((ema20-ema20.shift(3))/(.7*atr14).replace(0,np.nan)).fillna(0.))
    trend_score=trend_raw.clip(-1,1);trend_quality=(trend_score+1)*.5
    expansion=np.tanh(((ratio-1)/.20).replace([np.inf,-np.inf],np.nan).fillna(0.)).clip(-1,1)
    expansion_quality=(expansion+1)*.5
    margin=((c-hi20)/atr14.replace(0,np.nan)).replace([np.inf,-np.inf],np.nan).fillna(-10.)
    # New scores; each uses the same compression-release + upper-breakout event.
    scores={
      'COMPRESSION_DEPTH_VOLUME':.50*depth+.30*vol_quality+.20*close_quality,
      'VOLUME_PRESSURE_SCORE':.45*clv+.35*vol_score+.20*cmf,
      'TREND_EXPANSION_SCORE':.55*trend_score+.30*expansion+.15*clv,
      'SQUEEZE_QUALITY_SCORE':.25*depth+.25*vol_quality+.25*close_quality+.25*trend_quality,
      'ADAPTIVE_BREAKOUT_SCORE':.50*np.tanh(margin/.25)+.30*vol_score+.20*trend_score,
      'FLOW_BURST_SCORE':.55*cmf+.30*vol_score+.15*clv,
    }
    triggers={
      'COMPRESSION_DEPTH_VOLUME':base_setup&(depth>=.15)&(volz>=.25)&(close_quality>=.55),
      'VOLUME_PRESSURE_SCORE':base_setup&(scores['VOLUME_PRESSURE_SCORE']>=.30),
      'TREND_EXPANSION_SCORE':base_setup&(scores['TREND_EXPANSION_SCORE']>=.25),
      'SQUEEZE_QUALITY_SCORE':base_setup&(scores['SQUEEZE_QUALITY_SCORE']>=.60),
      'ADAPTIVE_BREAKOUT_SCORE':base_setup&(margin>(.08+.10*(ratio-1).clip(lower=0)))&(volz>=0),
      'FLOW_BURST_SCORE':base_setup&(cmf>=.08)&(volz>=.50),
    }
    exits=(c<ema20).fillna(False).to_numpy()
    meta={'high':h.to_numpy(float),'close':c.to_numpy(float),'atr':atr14.to_numpy(float),'ema20_exit':exits}
    return triggers,meta

def main():
    rows=[]
    for asset in ASSETS:
        f=pd.read_csv(os.path.join(DATA,asset+'_4h.csv'));n=len(f);split=int(n*SPLIT)
        triggers,meta=compute(f);models={}
        for name,e in triggers.items():models[name]=ref.stateful(e.fillna(False).to_numpy(),meta['ema20_exit'],meta)
        # Prior squeeze setups for reference; compare with the previous IS-selected improvement.
        old_candidates,_=ref.build_candidates(f)
        models['SQUEEZE_BASE']=ref.stateful(old_candidates['SQUEEZE_BASE'].fillna(False).to_numpy(),meta['ema20_exit'],meta)
        models['EMA50_TREND_FILTER']=ref.stateful(old_candidates['EMA50_TREND_FILTER'].fillna(False).to_numpy(),meta['ema20_exit'],meta)
        _,_,oldbull,_=ref.base.old.compute_loaded(f,None,1.3);models['WE_CURRENT_band1.3']=oldbull
        for name,b in models.items():
            ins=ref.base.stats(f,b,WARMUP,split);oos=ref.base.stats(f,b,split,n);stress=ref.base.stats(f,b,split,n,.001)
            rows.append({'asset':asset,'equation':name,'is_return':ins['return'],'is_sharpe':ins['sharpe'],'is_mdd':ins['mdd'],'is_turns':ins['turns'],'oos_return':oos['return'],'oos_sharpe':oos['sharpe'],'oos_mdd':oos['mdd'],'oos_turns':oos['turns'],'oos_exposure':oos['exposure'],'oos_fee10bp':stress['return']})
    d=pd.DataFrame(rows);path=os.path.join(OUT,'we_v5_squeeze_equations.csv');d.to_csv(path,index=False)
    cols=['is_return','is_sharpe','is_mdd','oos_return','oos_sharpe','oos_mdd','oos_turns','oos_exposure','oos_fee10bp']
    print('Equal-weight arithmetic mean of per-asset compounded returns; not pooled portfolio.')
    print(d.groupby('equation')[cols].mean().sort_values('is_sharpe',ascending=False).round(4).to_string())
    print('\nOOS per asset:');print(d.pivot(index='equation',columns='asset',values='oos_return').round(4).to_string())
    print(f'\nSaved {path}. Fixed equations; no changes based on OOS.')
if __name__=='__main__':main()
