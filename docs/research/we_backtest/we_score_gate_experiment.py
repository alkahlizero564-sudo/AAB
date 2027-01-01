#!/usr/bin/env python3
"""Exploratory Python port of WE for controlled reversal-filter comparisons.

Input: repository Binance OHLCV spot 4h files. Signal at close t executes at
open t+1. Long/flat spot simulation, no leverage, with explicit per-side costs.
Candidates compare the original ATR reversal band, fixed score gates, and
larger ATR-band multipliers. This is a screening model, not a Dart runtime test.
"""
from __future__ import annotations
import csv, glob, math, os
import numpy as np
import pandas as pd

ROOT=os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
DATA=os.path.join(ROOT,'docs/research/aor_backtest/data')
OUT=os.path.dirname(os.path.abspath(__file__))
ASSETS=['BTCUSDT','ETHUSDT','SOLUSDT','BNBUSDT']
THRESHOLDS=[None,0,5,10,15]
BAND_SCALES=[1.0,1.1,1.2,1.3]
FEE_PER_SIDE=0.0005
BARS_PER_YEAR=6*365
SPLIT_FRAC=0.70

def ema(v, p):
    v=np.asarray(v,float); out=np.full(len(v),np.nan)
    if len(v)<p: return out
    e=np.mean(v[:p]); out[p-1]=e; k=2/(p+1)
    for i in range(p,len(v)):
        e=v[i]*k+e*(1-k); out[i]=e
    return out

def sma(v,p):
    return pd.Series(v,dtype=float).rolling(p,min_periods=p).mean().to_numpy()

def atr(h,l,c,p=14):
    n=len(c); out=np.full(n,np.nan)
    if n<=p:return out
    tr=np.zeros(n)
    for i in range(1,n): tr[i]=max(h[i]-l[i],abs(h[i]-c[i-1]),abs(l[i]-c[i-1]))
    a=np.mean(tr[1:p+1]);out[p]=a
    for i in range(p+1,n): a=(a*(p-1)+tr[i])/p;out[i]=a
    return out

def tanh(v):
    if v>=20:return 1.0
    if v<=-20:return -1.0
    e=math.exp(2*v);return (e-1)/(e+1)

def epro(c):
    n=len(c); avg=np.full(n,np.nan); er=np.full(n,np.nan); scale=np.full(n,np.nan)
    for i in range(10,n):
        path=np.sum(np.abs(np.diff(c[i-10:i+1]))); net=abs(c[i]-c[i-10]);er[i]=net/path if path>0 else 0
    for i in range(20,n): scale[i]=np.median(np.abs(np.diff(c[i-20:i+1])))
    if n<30:return avg,er
    avg[29]=np.mean(c[:30]); fast=2/4;slow=2/31
    for i in range(30,n):
        s=scale[i];e=er[i]
        if not(np.isfinite(s) and np.isfinite(e) and np.isfinite(avg[i-1])):continue
        alpha=slow+(fast-slow)*e*e;ran=2.5*s;eps=max(1e-12,abs(c[i])*1e-12)
        avg[i]=avg[i-1]+alpha*ran*tanh((c[i]-avg[i-1])/(ran+eps))
    return avg,er

def fr(c):
    n=len(c);avg=np.full(n,np.nan);er=np.full(n,np.nan);scale=np.full(n,np.nan)
    for i in range(5,n):
        path=np.sum(np.abs(np.diff(c[i-5:i+1])));net=abs(c[i]-c[i-5]);er[i]=net/path if path>0 else 0
    for i in range(10,n):scale[i]=np.median(np.abs(np.diff(c[i-10:i+1])))
    if n<12:return avg
    avg[11]=np.mean(c[:12]);
    for i in range(12,n):
        s=scale[i];e=er[i]
        if not(np.isfinite(s) and np.isfinite(e) and np.isfinite(avg[i-1])):continue
        alpha=.25+(.90-.25)*e*e;ran=1.5*s;eps=max(1e-12,abs(c[i])*1e-12)
        avg[i]=avg[i-1]+alpha*ran*tanh((c[i]-avg[i-1])/(ran+eps))
    return avg

def hh(c,h,l,a):
    n=len(c);out=np.full(n,np.nan);er=np.zeros(n)
    for i in range(20,n):
        vol=np.sum(np.abs(np.diff(c[i-20:i+1])));er[i]=abs(c[i]-c[i-20])/vol if vol else 0
    kama=np.empty(n);kama[0]=c[0];fa=2/3;sa=2/31
    for i in range(1,n):
        sc=er[i]*(fa-sa)+sa;kama[i]=kama[i-1]+sc*sc*(c[i]-kama[i-1])
    zl=np.full(n,np.nan);volatility=np.full(n,np.nan);predictive=np.full(n,np.nan);velocity=np.full(n,np.nan)
    base=ema(c,20);smooth_er=ema(er,3);atr_mean=sma(a,30);alpha_raw=np.full(n,np.nan)
    for i in range(n):
        e=smooth_er[i] if np.isfinite(smooth_er[i]) else er[i]
        if np.isfinite(kama[i]) and np.isfinite(a[i]) and i>=9:
            corr=np.clip(.35*(c[i]-c[i-9])*e,-.6*a[i],.6*a[i]);zl[i]=kama[i]+corr
        else:zl[i]=kama[i]
        ratio=np.clip(a[i]/atr_mean[i],0,2)/2 if np.isfinite(a[i]) and np.isfinite(atr_mean[i]) and atr_mean[i]!=0 else 1
        factor=np.clip(.85*e+.15*ratio,0,1);alpha_raw[i]=2/31+factor*(2/3-2/31)
        if i>=5 and np.isfinite(base[i]) and np.isfinite(base[i-5]):velocity[i]=(base[i]-base[i-5])/5
    alpha=ema(alpha_raw,3);smooth_vel=ema(velocity,5)
    for i in range(n):
        if i==0:volatility[i]=c[i]
        else:
            al=alpha[i] if np.isfinite(alpha[i]) else 2/31
            volatility[i]=al*c[i]+(1-al)*volatility[i-1]
        if np.isfinite(base[i]) and np.isfinite(a[i]):
            sv=smooth_vel[i] if np.isfinite(smooth_vel[i]) else 0
            e=smooth_er[i] if np.isfinite(smooth_er[i]) else er[i]
            pred=np.clip(2*sv*e,-.70*a[i],.70*a[i]);predictive[i]=base[i]+.65*pred
        vals=[x for x in (zl[i],volatility[i],predictive[i]) if np.isfinite(x)]
        if len(vals)==3:out[i]=sorted(vals)[1]
    return out

def _build_we_arrays(h,l,c,src,safe_close,body,av,epro_avg,epro_er,fr_line,hh_line,threshold,band_scale=1.0):
    n=len(c);score=np.full(n,np.nan);line=np.full(n,np.nan);bull=np.ones(n,bool);sig=np.zeros(n,int)
    erp=10;ers=np.full(n,.5)
    for i in range(erp,n):
        path=np.sum(np.abs(np.diff(src[i-erp:i+1])));local=abs(src[i]-src[i-erp])/path if path>0 else 0
        ers[i]=.6*local+.4*np.clip(epro_er[i],0,1) if np.isfinite(epro_er[i]) else local
    zl=np.empty(n);ema1=src[0];ema2=src[0];zl[0]=src[0]
    for i in range(1,n):
        er=ers[i];fallback=abs(h[i]-l[i]) if np.isfinite(h[i]) and np.isfinite(l[i]) else 0
        a=av[i] if np.isfinite(av[i]) and av[i]>0 else (fallback if fallback>0 else max(abs(safe_close[i])*1e-4,1e-6))
        impulse=np.clip(abs(src[i]-src[i-1])/a,0,2);boost=(impulse-.65)*.22 if impulse>.65 else 0
        wick=.72 if er<.28 and body[i]<.35 else 1
        alpha=np.clip((.08+.28*er**1.15+boost)*wick,.06,.58)
        ema1=alpha*src[i]+(1-alpha)*ema1;ema2=alpha*ema1+(1-alpha)*ema2
        gain=1+.15*(1 if boost>0 else er);zl[i]=(1+gain)*ema1-gain*ema2
    period=6.5;a1=math.exp(-1.41421356*math.pi/period);b1=2*a1*math.cos(1.41421356*math.pi/period)
    c2=b1;c3=-(a1*a1);c1=1-c2-c3;wave=zl.copy()
    for i in range(2,n):wave[i]=c1*.5*(zl[i]+zl[i-1])+c2*wave[i-1]+c3*wave[i-2]
    prev_score=np.nan;state=0;last_sig=-999;peak=-np.finfo(float).max;trough=np.finfo(float).max
    for i in range(20,n):
        cur=wave[i];prev=wave[i-1];close=safe_close[i]
        fallback=abs(h[i]-l[i]) if np.isfinite(h[i]) and np.isfinite(l[i]) else 0
        a=av[i] if np.isfinite(av[i]) and av[i]>0 else (fallback if fallback>0 else max(abs(cur)*1e-4,1e-6));er=ers[i]
        s2=tanh((cur-wave[i-2])/(.85*a));s5=tanh((cur-wave[i-5])/(1.7*a));s9=tanh((cur-wave[i-9])/(2.6*a))
        ws=.5*s2+.3*s5+.2*s9;pb=tanh((close-cur)/(1.05*a));cs=[]
        for series in (epro_avg,fr_line,hh_line):
            if np.isfinite(series[i]) and i>=38 and np.isfinite(series[i-5]):
                cs.append(.55*tanh((series[i]-series[i-3])/(1.1*a))+.45*tanh((series[i]-series[i-5])/(1.8*a)))
            elif np.isfinite(series[i]) and np.isfinite(series[i-3]):cs.append(tanh((series[i]-series[i-3])/(1.1*a)))
        consensus=np.mean(cs) if cs else ws
        raw=100*(.5*ws+.25*pb+.25*consensus)*(.35+.65*er)
        prev_score=.52*raw+.48*prev_score if np.isfinite(prev_score) else raw;prev_score=np.clip(prev_score,-100,100);score[i]=prev_score
        band=band_scale*(.12+.30*(1-er)**1.3)*a
        falling=cur<prev;rising=cur>prev;canflip=(i-last_sig)>=3
        if state==0:
            state=1 if cur>=prev else -1;peak=cur;trough=cur
        elif state==1:
            peak=max(peak,cur);drop=peak-cur
            if canflip and falling and drop>=band and close<=cur+.1*a and (threshold is None or prev_score<=-threshold):
                state=-1;sig[i]=-1;last_sig=i;trough=cur
        else:
            trough=min(trough,cur);rise=cur-trough
            if canflip and rising and rise>=band and close>=cur-.1*a and (threshold is None or prev_score>=threshold):
                state=1;sig[i]=1;last_sig=i;peak=cur
        line[i]=cur;bull[i]=state==1
    bull[:20]=bull[20]
    return line,score,bull,sig

def compute_loaded(frame,threshold=None,band_scale=1.0):
    o=frame.open.to_numpy(float);h=frame.high.to_numpy(float);l=frame.low.to_numpy(float);c=frame.close.to_numpy(float)
    # bodyShare uses candle open in WE; pass correct body ratio through a global-free implementation adjustment.
    n=len(c);body=np.full(n,.5);rng=np.abs(h-l);ok=rng>1e-12;body[ok]=np.clip(np.abs(c[ok]-o[ok])/rng[ok],0,1)
    epro_avg,epro_er=epro(c);fr_line=fr(c);av=atr(h,l,c);hh_line=hh(c,h,l,av)
    safe=np.empty(n);src=np.empty(n);lastc=c[0];lasts=lastc
    for i in range(n):
        if np.isfinite(c[i]):
            lastc=c[i]
            if np.isfinite(h[i]) and np.isfinite(l[i]):lasts=(2*c[i]+h[i]+l[i])*.25
            else:lasts=c[i]
        safe[i]=lastc;src[i]=lasts
    return _build_we_arrays(h,l,c,src,safe,body,av,epro_avg,epro_er,fr_line,hh_line,threshold,band_scale)

def window_metrics(frame,bull,start,end,fee=FEE_PER_SIDE):
    """Long/flat spot, close[t] signal filled at open[t+1], measured open-to-open."""
    o=frame.open.to_numpy(float);n=len(o)
    pos=np.zeros(n,dtype=float)
    for i in range(1,n):
        if i>=21:pos[i]=1.0 if bull[i-1] else 0.0
    entry_fee=np.zeros(n)
    entry_fee[1:]=fee*np.abs(np.diff(pos))
    gross=o[1:]/o[:-1]-1.0
    factors=(1.0-entry_fee[:-1])*(1.0+pos[:-1]*gross)
    # Return windows refer to the interval beginning at bar-open index i.
    idx=np.arange(n-1);mask=(idx>=start)&(idx<end-1)
    factors=factors[mask];ret=factors-1.0
    if len(factors)==0:return {}
    equity=np.cumprod(factors)
    peak=np.maximum.accumulate(np.r_[1.0,equity]);dd=np.r_[1.0,equity]/peak-1.0
    vol=ret.std(ddof=1) if len(ret)>1 else 0.0
    sharpe=ret.mean()/vol*math.sqrt(BARS_PER_YEAR) if vol>0 else 0.0
    years=len(ret)/BARS_PER_YEAR
    cagr=equity[-1]**(1/years)-1 if years>0 and equity[-1]>0 else -1.0
    transitions=int(np.sum(np.abs(np.diff(pos[start:end]))))
    exposure=float(np.mean(pos[start:end-1])) if end-start>1 else 0.0
    return {'return':float(equity[-1]-1),'cagr':float(cagr),'sharpe':float(sharpe),'max_dd':float(dd.min()),'transitions':transitions,'exposure':exposure}

def main():
    rows=[]
    # Paired one-factor experiments: score gate with original band; band scale without score gate.
    candidates=[('baseline',None,1.0)]
    candidates += [(f'score>={t}',t,1.0) for t in (0,5,10,15)]
    candidates += [(f'bandx{b:.1f}',None,b) for b in BAND_SCALES[1:]]
    for asset in ASSETS:
        path=os.path.join(DATA,asset+'_4h.csv')
        if not os.path.exists(path):continue
        df=pd.read_csv(path);split=int(len(df)*SPLIT_FRAC);n=len(df)
        for label,threshold,band_scale in candidates:
            _,score,bull,sig=compute_loaded(df,threshold,band_scale)
            im=window_metrics(df,bull,40,split);om=window_metrics(df,bull,split,n)
            rows.append({'asset':asset,'candidate':label,'score_threshold':threshold if threshold is not None else -1,'band_scale':band_scale,'flips_full':int(np.sum(sig!=0)),'is_return':im['return'],'is_sharpe':im['sharpe'],'is_max_dd':im['max_dd'],'is_flips':im['transitions'],'oos_return':om['return'],'oos_cagr':om['cagr'],'oos_sharpe':om['sharpe'],'oos_max_dd':om['max_dd'],'oos_flips':om['transitions'],'oos_exposure':om['exposure']})
    out=pd.DataFrame(rows);out.to_csv(os.path.join(OUT,'we_score_gate_grid.csv'),index=False)
    print(out.to_string(index=False,float_format=lambda x:f'{x:.4f}'))
    print(f'\nData: project-stored Binance Spot OHLCV at {DATA}, 4h, through {df.open_time_utc.iloc[-1]}')
    print(f'Fee assumption: {FEE_PER_SIDE:.3%} per side; long/flat, 1x; close signal at next open; IS/OOS chronological split={SPLIT_FRAC:.0%}.')
if __name__=='__main__':main()
