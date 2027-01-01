#!/usr/bin/env python3
"""Fixed-rule comparison of seven additional OHLCV indicator families.
No grid search: equations and thresholds are frozen before running. Signals are
formed at close, filled next open; long/flat; costs are charged on turnover.
Exploratory only: the same historical OOS slice has been inspected previously.
"""
from __future__ import annotations
import os, math, importlib.util
import numpy as np
import pandas as pd
ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data');OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT'];FEE=.0005;SPLIT=.70;BARS_YEAR=2190;WARMUP=60
spec=importlib.util.spec_from_file_location('we_old_port',os.path.join(OUT,'we_score_gate_experiment.py'))
old=importlib.util.module_from_spec(spec);spec.loader.exec_module(old)

def rma(s,n): return s.ewm(alpha=1/n,adjust=False,min_periods=n).mean()
def stateful(enter,exit_,n,initial=False):
    b=np.zeros(n,dtype=bool);state=initial
    for i in range(n):
        if state:
            if bool(exit_[i]):state=False
        elif bool(enter[i]):state=True
        b[i]=state
    return b

def make_families(f):
    o=f.open.astype(float);h=f.high.astype(float);l=f.low.astype(float);c=f.close.astype(float);v=f.volume.astype(float)
    prev=c.shift(1);tr=pd.concat([(h-l).abs(),(h-prev).abs(),(l-prev).abs()],axis=1).max(axis=1)
    atr14=rma(tr,14);atr50=rma(tr,50);volreg=atr14/atr50
    ema10=c.ewm(span=10,adjust=False,min_periods=10).mean();ema20=c.ewm(span=20,adjust=False,min_periods=20).mean();ema30=c.ewm(span=30,adjust=False,min_periods=30).mean()
    high20=h.rolling(20,min_periods=20).max().shift(1);low20=l.rolling(20,min_periods=20).min().shift(1)
    volmed=v.rolling(20,min_periods=20).median();relvol=v/volmed
    n=len(f);families={}
    # 1) Prior-channel breakout only when ATR is expanding vs its slower baseline.
    enter=(c>high20)&(volreg>1.05);exit_=(c<ema10)
    families['VOL_CHANNEL_BREAK']=stateful(enter.fillna(False).to_numpy(),exit_.fillna(False).to_numpy(),n)
    # 2) Bollinger squeeze release plus a confirmed upper-channel break and relative volume.
    mid=c.rolling(20,min_periods=20).mean();sd=c.rolling(20,min_periods=20).std(ddof=0)
    bb_width=(4*sd)/mid
    kc_width=(3*atr14)/mid
    squeeze=bb_width<kc_width
    release=squeeze.shift(1,fill_value=False)&(~squeeze)&(c>high20)&(relvol>=1.20)
    families['SQUEEZE_VOL_BREAK']=stateful(release.fillna(False).to_numpy(),(c<ema20).fillna(False).to_numpy(),n)
    # 3) Chaikin money-flow proxy; candle close-location is not true bid/ask delta.
    span=(h-l).replace(0,np.nan);mfm=((2*c-h-l)/span).fillna(0.)
    cmf=(mfm*v).rolling(20,min_periods=20).sum()/v.rolling(20,min_periods=20).sum().replace(0,np.nan)
    ent=(c>ema30)&(cmf>.05);ex=(c<ema30)|(cmf<-.02)
    families['CMF_VOLUME_FLOW']=stateful(ent.fillna(False).to_numpy(),ex.fillna(False).to_numpy(),n)
    # 4) OBV fast/slow flow agreement with medium-term price filter.
    obv_step=np.sign(c.diff()).fillna(0.)*v;obv=obv_step.cumsum()
    obv_fast=obv.ewm(span=8,adjust=False,min_periods=8).mean();obv_slow=obv.ewm(span=21,adjust=False,min_periods=21).mean()
    ent=(obv_fast>obv_slow)&(c>ema30);ex=(obv_fast<obv_slow)|(c<ema30)
    families['OBV_FLOW_TREND']=stateful(ent.fillna(False).to_numpy(),ex.fillna(False).to_numpy(),n)
    # 5) Wilder directional movement with ADX entry/exit hysteresis.
    up=h.diff();down=-l.diff();plus_dm=up.where((up>down)&(up>0),0.);minus_dm=down.where((down>up)&(down>0),0.)
    pdi=100*rma(plus_dm,14)/atr14.replace(0,np.nan);mdi=100*rma(minus_dm,14)/atr14.replace(0,np.nan)
    dx=100*(pdi-mdi).abs()/(pdi+mdi).replace(0,np.nan);adx=rma(dx,14)
    ent=(pdi>mdi)&(adx>20);ex=(pdi<=mdi)|(adx<15)
    families['DMI_ADX_TREND']=stateful(ent.fillna(False).to_numpy(),ex.fillna(False).to_numpy(),n)
    # 6) RSI(14) mean-reversion: buy recovery above 30; exit overbought or renewed weakness.
    d=c.diff();gain=d.clip(lower=0);loss=-d.clip(upper=0);rs=rma(gain,14)/rma(loss,14).replace(0,np.nan)
    rsi=100-100/(1+rs);rsi=rsi.fillna(50.)
    rsi_np=rsi.to_numpy();rsi_enter=np.zeros(n,bool);rsi_exit=np.zeros(n,bool)
    rsi_enter[1:]=(rsi_np[:-1]<30)&(rsi_np[1:]>=30)
    rsi_exit=(rsi_np>=65)|(rsi_np<25)
    families['RSI_MEAN_REVERSION']=stateful(rsi_enter,rsi_exit,n)
    # 7) 12-bar impulse scaled by realized volatility, gated by volume expansion.
    logret=np.log(c/c.shift(1));rv20=logret.rolling(20,min_periods=20).std(ddof=0)
    rz=np.log(c/c.shift(12))/(rv20*np.sqrt(12))
    ent=(rz>.80)&(relvol>1.0)&(volreg>=.90);ex=(rz<0)|(c<ema20)
    families['RVOL_NORMALIZED_MOMENTUM']=stateful(ent.fillna(False).to_numpy(),ex.fillna(False).to_numpy(),n)
    return families

def stats(f,bull,start,end,fee=FEE):
    o=f.open.to_numpy(float);n=len(o);pos=np.zeros(n)
    for i in range(1,n):
        if i>=WARMUP+1:pos[i]=1. if bull[i-1] else 0.
    charges=np.zeros(n);charges[1:]=fee*np.abs(np.diff(pos));gross=o[1:]/o[:-1]-1
    fac=(1-charges[:-1])*(1+pos[:-1]*gross);ix=np.arange(n-1);fac=fac[(ix>=start)&(ix<end-1)]
    if not len(fac):return {'return':np.nan,'sharpe':np.nan,'mdd':np.nan,'turns':0,'exposure':np.nan}
    r=fac-1;eq=np.cumprod(fac);dd=np.r_[1.,eq]/np.maximum.accumulate(np.r_[1.,eq])-1
    sd=r.std(ddof=1);sh=r.mean()/sd*math.sqrt(BARS_YEAR) if sd>0 else 0.
    return {'return':float(eq[-1]-1),'sharpe':float(sh),'mdd':float(dd.min()),'turns':int(np.sum(np.abs(np.diff(pos[start:end])))),'exposure':float(pos[start:end].mean())}
def signal_hit(f,bull,start,end,horizon=12):
    o=f.open.to_numpy(float);c=f.close.to_numpy(float);hit=[]
    for i in range(max(start,1),min(end-1-horizon,len(bull)-1)):
        if bull[i]!=bull[i-1]:
            entry=o[i+1];exitp=c[i+1+horizon]
            if np.isfinite(entry) and entry>0 and np.isfinite(exitp):hit.append((1 if bull[i] else -1)*(exitp/entry-1)>0)
    return float(np.mean(hit)) if hit else np.nan

def main():
    rows=[]
    for asset in ASSETS:
        f=pd.read_csv(os.path.join(DATA,asset+'_4h.csv'));n=len(f);split=int(n*SPLIT)
        _,_,oldbull,_=old.compute_loaded(f,None,1.3);fams=make_families(f)
        allsystems={'WE_CURRENT_band1.3':oldbull,**fams}
        for name,b in allsystems.items():
            ins=stats(f,b,WARMUP,split);oos=stats(f,b,split,n);stress=stats(f,b,split,n,.001)
            rows.append({'asset':asset,'family':name,'is_return':ins['return'],'is_sharpe':ins['sharpe'],'is_mdd':ins['mdd'],'is_turns':ins['turns'],'oos_return':oos['return'],'oos_sharpe':oos['sharpe'],'oos_mdd':oos['mdd'],'oos_turns':oos['turns'],'oos_exposure':oos['exposure'],'oos_fee10bp':stress['return'],'oos_direction_hit12':signal_hit(f,b,split,n)})
    d=pd.DataFrame(rows);out=os.path.join(OUT,'we_v3_market_families.csv');d.to_csv(out,index=False)
    cols=['is_return','is_sharpe','is_mdd','oos_return','oos_sharpe','oos_mdd','oos_turns','oos_exposure','oos_fee10bp','oos_direction_hit12']
    print('Equal-weight arithmetic mean across assets; not pooled-portfolio returns.')
    print(d.groupby('family')[cols].mean().round(4).to_string())
    print('\nPer asset:');print(d.to_string(index=False,float_format=lambda x:f'{x:.4f}'))
    print(f'\nSaved {out}; data 4h Binance Spot 2021-01-01..2026-12-05; 70/30 chronological; next-open fill; 5bp per side.')
if __name__=='__main__':main()
