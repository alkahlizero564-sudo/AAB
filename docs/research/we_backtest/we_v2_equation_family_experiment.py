#!/usr/bin/env python3
"""Exploratory WE equation-family study on historical OHLCV.
Families: FLOW, TREND, BLEND. Python prototypes only; no Dart runtime test.
"""
from __future__ import annotations
import os, math, importlib.util
import numpy as np
import pandas as pd
ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data'); OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT']; FEE_PER_SIDE=.0005; SPLIT_FRAC=.70; BARS_PER_YEAR=6*365; WARMUP=36
spec=importlib.util.spec_from_file_location('we_old_port',os.path.join(OUT,'we_score_gate_experiment.py'))
old=importlib.util.module_from_spec(spec);spec.loader.exec_module(old)
def tanh(x):
    if x>=20:return 1.
    if x<=-20:return -1.
    e=math.exp(2*x);return (e-1)/(e+1)
def atr_rma(h,l,c,p=14):
    n=len(c);out=np.full(n,np.nan);tr=np.zeros(n)
    for i in range(1,n):tr[i]=max(h[i]-l[i],abs(h[i]-c[i-1]),abs(l[i]-c[i-1]))
    if n<=p:return out
    a=float(np.mean(tr[1:p+1]));out[p]=a
    for i in range(p+1,n):a=(a*(p-1)+tr[i])/p;out[i]=a
    return out
def build_new(frame,family='FLOW',threshold=18,confirm_bars=2):
    n=len(frame);score=np.zeros(n);line=np.full(n,np.nan);trail=np.full(n,np.nan);bull=np.ones(n,bool);signals=np.zeros(n,int)
    if n<40:return score,line,trail,bull,signals
    o=frame.open.to_numpy(float);hh=frame.high.to_numpy(float);ll=frame.low.to_numpy(float);cc=frame.close.to_numpy(float);vv=frame.volume.to_numpy(float)
    c=np.empty(n);h=np.empty(n);l=np.empty(n);last=0.
    for i in range(n):
        if np.isfinite(cc[i]):last=cc[i]
        c[i]=last;h[i]=hh[i] if np.isfinite(hh[i]) else last;l[i]=ll[i] if np.isfinite(ll[i]) else last
    atr=atr_rma(h,l,c);src=(2*c+h+l)*.25
    volmed=pd.Series(np.where(np.isfinite(vv)&(vv>=0),vv,0.)).rolling(20,min_periods=20).median().to_numpy()
    ef=np.empty(n);es=np.empty(n);ef[0]=es[0]=c[0]
    for i in range(1,n):ef[i]=ef[i-1]+(2/9)*(c[i]-ef[i-1]);es[i]=es[i-1]+(2/33)*(c[i]-es[i-1])
    line[0]=src[0]
    for i in range(1,n):
        er=0.
        if i>=12:
            path=float(np.sum(np.abs(np.diff(c[i-12:i+1]))));er=abs(c[i]-c[i-12])/path if path>0 else 0.
        z=[]
        for lag,scale in ((4,1.8),(12,3.2),(36,5.2)):
            z.append(tanh((c[i]-c[i-lag])/(scale*atr[i])) if i>=lag and np.isfinite(atr[i]) and atr[i]>0 else 0.)
        momentum=.25*z[0]+.40*z[1]+.35*z[2]
        signed_er=(1. if c[i]>=c[i-12] else -1.)*er if i>=12 else 0.
        loc=0.
        if i>=31:
            hi=float(np.max(h[i-31:i+1]));lo=float(np.min(l[i-31:i+1]));loc=float(np.clip(2*(c[i]-lo)/(hi-lo)-1,-1,1)) if hi>lo else 0.
        body=float(np.clip((c[i]-o[i])/(h[i]-l[i]),-1,1)) if np.isfinite(o[i]) and h[i]-l[i]>1e-12 else 0.
        pressure=0.
        if i>=19 and np.isfinite(volmed[i]) and volmed[i]>0 and np.isfinite(vv[i]) and vv[i]>=0:pressure=body*tanh(math.log(max(vv[i]/volmed[i],1e-6)))
        trend=tanh((ef[i]-es[i])/(2.*atr[i])) if np.isfinite(atr[i]) and atr[i]>0 else 0.
        meanrev=-tanh((c[i]-float(np.mean(c[i-31:i+1])))/(2.5*atr[i])) if i>=31 and np.isfinite(atr[i]) and atr[i]>0 else 0.
        if family=='FLOW':raw=100*(.52*momentum+.20*signed_er+.18*loc+.10*pressure)
        elif family=='TREND':raw=100*(.65*trend+.20*signed_er+.10*loc+.05*pressure)
        elif family=='BLEND':raw=100*(.60*meanrev+.25*momentum+.10*signed_er+.05*pressure)
        else:raise ValueError(family)
        score[i]=float(np.clip(.35*raw+.65*score[i-1],-100,100))
        alpha=float(np.clip(.12+.25*er+.08*abs(score[i])/100,.10,.48)) if np.isfinite(atr[i]) and atr[i]>0 else .20
        line[i]=line[i-1]+alpha*(src[i]-line[i-1]);bull[i]=bull[i-1]
        if i<WARMUP:trail[i]=line[i];continue
        if i==WARMUP:
            state=1 if score[i]>=0 else -1;bull[i]=state==1;dist=(1.10-.35*er)*atr[i] if np.isfinite(atr[i]) else 0.
            trail[i]=line[i]-dist if state==1 else line[i]+dist;pending=0;count=0;continue
        state=1 if bull[i-1] else -1;opposite=-state
        qualifies=score[i]<=-threshold if opposite==-1 else score[i]>=threshold
        if qualifies:
            if pending==opposite:count+=1
            else:pending=opposite;count=1
        else:pending=0;count=0
        if count>=confirm_bars:state=opposite;signals[i]=state;pending=0;count=0
        bull[i]=state==1;dist=(1.10-.35*er)*atr[i] if np.isfinite(atr[i]) else 0.
        if signals[i]:trail[i]=line[i]-dist if state==1 else line[i]+dist
        elif state==1:trail[i]=max(trail[i-1],line[i]-dist)
        else:trail[i]=min(trail[i-1],line[i]+dist)
    bull[:WARMUP]=bull[WARMUP]
    return score,line,trail,bull,signals
def backtest(frame,bull,start,end,fee=FEE_PER_SIDE):
    o=frame.open.to_numpy(float);n=len(o);pos=np.zeros(n)
    for i in range(1,n):
        if i>=WARMUP+1:pos[i]=1. if bull[i-1] else 0.
    fees=np.zeros(n);fees[1:]=fee*np.abs(np.diff(pos));gross=o[1:]/o[:-1]-1;fac=(1-fees[:-1])*(1+pos[:-1]*gross)
    ix=np.arange(n-1);fac=fac[(ix>=start)&(ix<end-1)]
    if not len(fac):return {}
    ret=fac-1;eq=np.cumprod(fac);peak=np.maximum.accumulate(np.r_[1.,eq]);dd=np.r_[1.,eq]/peak-1
    vol=ret.std(ddof=1) if len(ret)>1 else 0.;sh=ret.mean()/vol*math.sqrt(BARS_PER_YEAR) if vol>0 else 0.
    return {'return':float(eq[-1]-1),'sharpe':float(sh),'max_dd':float(dd.min()),'flips':int(np.sum(np.abs(np.diff(pos[start:end]))))}
def hit_rate(frame,signals,start,end,horizon=12):
    o=frame.open.to_numpy(float);c=frame.close.to_numpy(float);hits=[]
    for i in range(start,end-1-horizon):
        if signals[i]:
            entry=o[i+1];exitp=c[i+1+horizon]
            if np.isfinite(entry) and entry>0 and np.isfinite(exitp):hits.append((1 if signals[i]>0 else -1)*(exitp/entry-1)>0)
    return float(np.mean(hits)) if hits else float('nan')
def main():
    rows=[]
    for asset in ASSETS:
        f=pd.read_csv(os.path.join(DATA,asset+'_4h.csv'));n=len(f);split=int(n*SPLIT_FRAC)
        _,_,oldbull,_=old.compute_loaded(f,None,1.3)
        for name,fam in [('WE_old_band1.3',None),('WE_new_FLOW','FLOW'),('WE_new_TREND','TREND'),('WE_new_BLEND','BLEND')]:
            if fam is None:bull=oldbull;signals=np.zeros(n,int)
            else:_,_,_,bull,signals=build_new(f,fam,18,2)
            a=backtest(f,bull,40,split);b=backtest(f,bull,split,n);stress=backtest(f,bull,split,n,.001)
            rows.append({'asset':asset,'candidate':name,'is_return':a['return'],'is_sharpe':a['sharpe'],'is_mdd':a['max_dd'],'is_flips':a['flips'],'oos_return':b['return'],'oos_sharpe':b['sharpe'],'oos_mdd':b['max_dd'],'oos_flips':b['flips'],'oos_return_fee10bp':stress['return'],'oos_signal_hit12':hit_rate(f,signals,split,n,12) if fam else np.nan})
    d=pd.DataFrame(rows);path=os.path.join(OUT,'we_v2_equation_grid.csv');d.to_csv(path,index=False)
    cols=['is_return','is_sharpe','oos_return','oos_sharpe','oos_mdd','oos_flips','oos_return_fee10bp','oos_signal_hit12']
    print('EQUAL-WEIGHT ASSET MEANS (not a pooled portfolio)');print(d.groupby('candidate')[cols].mean().round(4).to_string())
    print('\nPER ASSET');print(d.to_string(index=False,float_format=lambda x:f'{x:.4f}'))
    print(f'\nSaved {path}\nData: Binance Spot 4h 2021-01-01 to 2026-12-05; chronological 70/30 split; signal at close/fill at next open; long/flat; 5 bp per side, with 10 bp stress.')
if __name__=='__main__':main()
