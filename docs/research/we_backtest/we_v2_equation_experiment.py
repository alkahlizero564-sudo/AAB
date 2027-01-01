#!/usr/bin/env python3
"""Exploratory port of a new WE equation using OHLCV features only.

New components: multi-horizon ATR-normalized price impulse, signed 12-bar
path efficiency, 32-bar range location, relative-volume candle pressure, an
adaptive first-order price filter, and persistent score-threshold reversals.
This is an exploratory Python port, not a Dart runtime test or a profitability claim.
"""
from __future__ import annotations
import os, math
import numpy as np
import pandas as pd

ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data')
OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT']
FEE_PER_SIDE=0.0005
SPLIT_FRAC=0.70
BARS_PER_YEAR=6*365
WARMUP=36

spec_path=os.path.join(OUT,'we_score_gate_experiment.py')
import importlib.util
spec=importlib.util.spec_from_file_location('we_old_port',spec_path)
old=importlib.util.module_from_spec(spec);spec.loader.exec_module(old)


def tanh(x):
    if x>=20:return 1.0
    if x<=-20:return -1.0
    e=math.exp(2*x);return (e-1)/(e+1)


def rma_atr(h,l,c,p=14):
    n=len(c);out=np.full(n,np.nan);tr=np.zeros(n)
    for i in range(1,n):tr[i]=max(h[i]-l[i],abs(h[i]-c[i-1]),abs(l[i]-c[i-1]))
    if n<=p:return out
    a=float(np.mean(tr[1:p+1]));out[p]=a
    for i in range(p+1,n):a=(a*(p-1)+tr[i])/p;out[i]=a
    return out


def rolling_median(v,window):
    return pd.Series(v,dtype=float).rolling(window,min_periods=window).median().to_numpy()


def build_v2(frame,threshold=18,confirm_bars=2):
    n=len(frame)
    score=np.zeros(n,float);line=np.full(n,np.nan);trail=np.full(n,np.nan)
    bullish=np.ones(n,bool);signals=np.zeros(n,int)
    if n<40:
        return score,line,trail,bullish,signals
    o=frame.open.to_numpy(float);h=frame.high.to_numpy(float);l=frame.low.to_numpy(float)
    c=frame.close.to_numpy(float);v=frame.volume.to_numpy(float)
    safe_c=np.empty(n);safe_h=np.empty(n);safe_l=np.empty(n);last=0.0
    for i in range(n):
        if np.isfinite(c[i]):last=c[i]
        safe_c[i]=last
        safe_h[i]=h[i] if np.isfinite(h[i]) else last
        safe_l[i]=l[i] if np.isfinite(l[i]) else last
    a=rma_atr(safe_h,safe_l,safe_c,14)
    src=(safe_c*2+safe_h+safe_l)*.25
    volmed=rolling_median(np.where(np.isfinite(v)&(v>=0),v,0.0),20)
    line[0]=src[0]
    for i in range(1,n):
        er=0.0
        if i>=12:
            path=float(np.sum(np.abs(np.diff(safe_c[i-12:i+1]))))
            er=abs(safe_c[i]-safe_c[i-12])/path if path>0 else 0.0
        z1=z2=z3=0.0
        if i>=4 and np.isfinite(a[i]) and a[i]>0:z1=tanh((safe_c[i]-safe_c[i-4])/(1.8*a[i]))
        if i>=12 and np.isfinite(a[i]) and a[i]>0:z2=tanh((safe_c[i]-safe_c[i-12])/(3.2*a[i]))
        if i>=36 and np.isfinite(a[i]) and a[i]>0:z3=tanh((safe_c[i]-safe_c[i-36])/(5.2*a[i]))
        momentum=.25*z1+.40*z2+.35*z3
        signed_er=(1.0 if safe_c[i]>=safe_c[i-12] else -1.0)*er if i>=12 else 0.0
        loc=0.0
        if i>=31:
            hi=float(np.max(safe_h[i-31:i+1]));lo=float(np.min(safe_l[i-31:i+1]));span=hi-lo
            loc=(2*(safe_c[i]-lo)/span-1) if span>0 else 0.0
            loc=float(np.clip(loc,-1,1))
        body=0.0;denom=safe_h[i]-safe_l[i]
        if np.isfinite(o[i]) and denom>1e-12:body=float(np.clip((safe_c[i]-o[i])/denom,-1,1))
        pressure=0.0
        if i>=19 and np.isfinite(volmed[i]) and volmed[i]>0 and np.isfinite(v[i]) and v[i]>=0:
            vr=max(v[i]/volmed[i],1e-6);pressure=body*tanh(math.log(vr))
        raw=100*(.52*momentum+.20*signed_er+.18*loc+.10*pressure)
        if i==0:score[i]=raw
        else:score[i]=.35*raw+.65*score[i-1]
        score[i]=float(np.clip(score[i],-100,100))
        if np.isfinite(a[i]) and a[i]>0:
            alpha=float(np.clip(.12+.25*er+.08*abs(score[i])/100,.10,.48))
        else:alpha=.20
        line[i]=line[i-1]+alpha*(src[i]-line[i-1])
        bullish[i]=bullish[i-1]
        trail[i]=trail[i-1] if np.isfinite(trail[i-1]) else line[i]
        if i<WARMUP:
            trail[i]=line[i]
            continue
        if i==WARMUP:
            state=1 if score[i]>=0 else -1
            bullish[i]=state==1
            dist=(1.10-.35*er)*a[i] if np.isfinite(a[i]) else 0.0
            trail[i]=line[i]-dist if state==1 else line[i]+dist
            pending=0;pending_count=0
            continue
        state=1 if bullish[i-1] else -1
        opposite=-1 if state==1 else 1
        qualifies=(score[i]<=-threshold) if opposite==-1 else (score[i]>=threshold)
        if qualifies:
            if pending==opposite:pending_count+=1
            else:pending=opposite;pending_count=1
        else:
            pending=0;pending_count=0
        if pending_count>=confirm_bars:
            state=opposite;signals[i]=state;pending=0;pending_count=0
        bullish[i]=state==1
        dist=(1.10-.35*er)*a[i] if np.isfinite(a[i]) else 0.0
        if signals[i]!=0:
            trail[i]=line[i]-dist if state==1 else line[i]+dist
        elif state==1:
            trail[i]=max(trail[i-1],line[i]-dist)
        else:
            trail[i]=min(trail[i-1],line[i]+dist)
    bullish[:WARMUP]=bullish[WARMUP]
    return score,line,trail,bullish,signals


def metrics(frame,bull,start,end,fee=FEE_PER_SIDE):
    o=frame.open.to_numpy(float);n=len(o);pos=np.zeros(n)
    for i in range(1,n):
        if i>=WARMUP+1:pos[i]=1.0 if bull[i-1] else 0.0
    fees=np.zeros(n);fees[1:]=fee*np.abs(np.diff(pos))
    gross=o[1:]/o[:-1]-1;fac=(1-fees[:-1])*(1+pos[:-1]*gross)
    ix=np.arange(n-1);mask=(ix>=start)&(ix<end-1);fac=fac[mask];ret=fac-1
    if not len(fac):return {}
    eq=np.cumprod(fac);peak=np.maximum.accumulate(np.r_[1,eq]);dd=np.r_[1,eq]/peak-1
    vol=ret.std(ddof=1) if len(ret)>1 else 0
    sh=ret.mean()/vol*math.sqrt(BARS_PER_YEAR) if vol>0 else 0
    return {'return':float(eq[-1]-1),'sharpe':float(sh),'max_dd':float(dd.min()),'flips':int(np.sum(np.abs(np.diff(pos[start:end]))))}


def candidate_set(frame,split):
    specs=[(15,1),(18,2),(22,3)]
    out=[]
    # Previous best-known WE engine for a same-data reference.
    _,_,oldbull,_=old.compute_loaded(frame,None,1.3)
    for name,bull in [('WE_old_band1.3',oldbull)]:
        out.append((name,bull))
    for threshold,confirm in specs:
        score,line,trail,bull,sig=build_v2(frame,threshold,confirm)
        out.append((f'WE_new_t{threshold}_c{confirm}',bull))
    return out


def main():
    rows=[]
    for asset in ASSETS:
        f=pd.read_csv(os.path.join(DATA,asset+'_4h.csv'));n=len(f);split=int(n*SPLIT_FRAC)
        for name,bull in candidate_set(f,split):
            a=metrics(f,bull,40,split);b=metrics(f,bull,split,n);stress=metrics(f,bull,split,n,fee=.001)
            rows.append({'asset':asset,'candidate':name,'is_return':a['return'],'is_sharpe':a['sharpe'],'is_mdd':a['max_dd'],'is_flips':a['flips'],'oos_return':b['return'],'oos_sharpe':b['sharpe'],'oos_mdd':b['max_dd'],'oos_flips':b['flips'],'oos_return_fee10bp':stress['return']})
    d=pd.DataFrame(rows);path=os.path.join(OUT,'we_v2_equation_grid.csv');d.to_csv(path,index=False)
    cols=['is_return','is_sharpe','oos_return','oos_sharpe','oos_mdd','oos_flips','oos_return_fee10bp']
    print('MEAN BY CANDIDATE (equal-weight mean of four assets)')
    print(d.groupby('candidate')[cols].mean().round(4).to_string())
    print('\nPER-ASSET')
    print(d.to_string(index=False,float_format=lambda x:f'{x:.4f}'))
    print(f'\nSaved: {path}')
    print('Data: Binance Spot 4h, 2021-01-01 to 2026-12-05; 70/30 chronological split; signal at close, fill next open; long/flat; 5 bp each side plus 10 bp stress.')

if __name__=='__main__':main()
