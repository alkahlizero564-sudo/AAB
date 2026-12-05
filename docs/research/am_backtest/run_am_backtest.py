#!/usr/bin/env python3
import csv, math, json
from pathlib import Path
from datetime import datetime

RESEARCH = Path(__file__).resolve().parents[1]
DATA = RESEARCH / 'lo_backtest' / 'BTCUSDT_4h_binance_spot.csv'
OUT = Path(__file__).resolve().parent
START_CAPITAL = 100.0
RISK_PCT = 0.01
RR = 1.0
COST_RT = 0.001  # 10 bps round-trip: commission + spread/slippage proxy

class C:
    def __init__(self, r):
        self.t = datetime.fromisoformat(r['open_time_utc'])
        self.o, self.h, self.l, self.c = map(float, (r['open'],r['high'],r['low'],r['close']))
        self.v = float(r['volume'])

def atr(c, p=14):
    out=[math.nan]*len(c); tr=[0.0]*len(c)
    for i in range(1,len(c)):
        tr[i]=max(c[i].h-c[i].l,abs(c[i].h-c[i-1].c),abs(c[i].l-c[i-1].c))
    if len(c)>p:
        a=sum(tr[1:p+1])/p; out[p]=a
        for i in range(p+1,len(c)):
            a=(a*(p-1)+tr[i])/p; out[i]=a
    return out

def ema(c, p=200):
    out=[math.nan]*len(c)
    if len(c)<p:return out
    e=sum(x.c for x in c[:p])/p; out[p-1]=e; k=2/(p+1)
    for i in range(p,len(c)):
        e=c[i].c*k+e*(1-k); out[i]=e
    return out

def signals(c):
    av=atr(c); em=ema(c); n=len(c); end=n-1; out=[]; used=set()
    def a(i):
        x=av[i]; return x if math.isfinite(x) and x>0 else max(c[i].h-c[i].l,0)
    for i in range(2,end):
        r_i=i-2; r=c[r_i];
        if r_i<20 or a(r_i)<=0 or r.h-r.l>1.8*a(r_i): continue
        ph=max(x.h for x in c[r_i-20:r_i]); pl=min(x.l for x in c[r_i-20:r_i])
        if r.h<=ph and r.l>=pl: continue
        sw=c[i-1]; cf=c[i]; mid=(r.h+r.l)/2; sa=a(i-1)
        if not math.isfinite(em[i]): continue
        low=sw.l<r.l and r.l-sw.l>=.05*sa and sw.c>r.l
        high=sw.h>r.h and sw.h-r.h>=.05*sa and sw.c<r.h
        d=1 if low and cf.c>cf.o and cf.c>mid else (-1 if high and cf.c<cf.o and cf.c<mid else 0)
        if not d or r_i in used: continue
        if (d>0 and cf.c<em[i]) or (d<0 and cf.c>em[i]): continue
        entry=cf.c; stop=(sw.l-.05*sa) if d>0 else (sw.h+.05*sa); risk=(entry-stop)*d
        if risk<=0 or risk>4*sa: continue
        used.add(r_i); out.append(dict(signal_i=i, signal_time=cf.t.isoformat(), d=d, signal_close=entry, stop_from_close=stop, risk_close=risk))
    return out

def simulate(c, sigs):
    cap=START_CAPITAL; peak=cap; maxdd=0; next_free=0; trades=[]
    for s in sigs:
        i=s['signal_i']+1
        if i>=len(c) or i<next_free: continue
        entry=c[i].o; stop=s['stop_from_close']+(entry-s['signal_close']); risk_per_unit=(entry-stop)*s['d']
        if risk_per_unit<=0: continue
        target=entry+s['d']*RR*risk_per_unit
        risk_cash=cap*RISK_PCT; qty=risk_cash/risk_per_unit
        exit_i=None; reason='open_end'; r_mult=None
        for j in range(i,len(c)):
            stop_hit=(c[j].l<=stop) if s['d']>0 else (c[j].h>=stop)
            tp_hit=(c[j].h>=target) if s['d']>0 else (c[j].l<=target)
            if stop_hit: exit_i=j; reason='stop'; r_mult=-1; break
            if tp_hit: exit_i=j; reason='target'; r_mult=RR; break
        if exit_i is None:
            exit_i=len(c)-1; r_mult=(c[exit_i].c-entry)*s['d']/risk_per_unit
        fee=abs(entry*qty)*COST_RT
        pnl=risk_cash*r_mult-fee
        cap+=pnl; peak=max(peak,cap); maxdd=max(maxdd,peak-cap)
        trades.append({**s,'entry_i':i,'entry_time':c[i].t.isoformat(),'exit_i':exit_i,'exit_time':c[exit_i].t.isoformat(),'entry':entry,'stop':stop,'target':target,'risk_cash':risk_cash,'qty':qty,'reason':reason,'r_gross':r_mult,'fee':fee,'pnl':pnl,'equity':cap})
        next_free=exit_i+1
    return trades,cap,maxdd

def metrics(ts):
    closed=[t for t in ts if t['reason']!='open_end']
    wins=sum(t['pnl']>0 for t in closed); loss=sum(t['pnl']<0 for t in closed)
    gp=sum(t['pnl'] for t in closed if t['pnl']>0); gl=-sum(t['pnl'] for t in closed if t['pnl']<0)
    return dict(trades=len(closed),wins=wins,losses=loss,win_rate_pct=round(wins/len(closed)*100,2) if closed else 0,net_pnl=round(sum(t['pnl'] for t in closed),4),final_equity=round(START_CAPITAL+sum(t['pnl'] for t in closed),4),profit_factor=round(gp/gl,3) if gl else None,max_drawdown=round(max(t.get('drawdown',0) for t in closed),4) if closed else 0,targets=sum(t['reason']=='target' for t in closed),stops=sum(t['reason']=='stop' for t in closed),open_end=sum(t['reason']=='open_end' for t in ts))

with DATA.open() as f: c=[C(r) for r in csv.DictReader(f)]
sigs=signals(c); ts,final,dd=simulate(c,sigs)
for t in ts:
    t['drawdown']=max(0, max(x['equity'] for x in ts[:ts.index(t)+1])-t['equity'])
split=int(len(c)*.7); oos=[t for t in ts if t['entry_i']>=split]; ins=[t for t in ts if t['entry_i']<split]
result={'data':{'file':str(DATA),'bars':len(c),'start':c[0].t.isoformat(),'end':c[-1].t.isoformat(),'symbol':'BTCUSDT','timeframe':'4h'},'assumptions':{'initial_capital':START_CAPITAL,'risk_per_trade_pct':RISK_PCT*100,'rr':RR,'cost_round_trip_pct':COST_RT*100,'entry':'next bar open','same_bar_conflict':'stop first','leverage':'none stated; position sized by risk'},'signals':len(sigs),'all':metrics(ts),'in_sample':metrics(ins),'out_of_sample':metrics(oos),'max_drawdown_equity':round(dd,4)}
OUT.mkdir(parents=True,exist_ok=True)
(OUT/'am_backtest_result.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
with (OUT/'am_trades.csv').open('w',newline='') as f:
    if ts:
        w=csv.DictWriter(f,fieldnames=ts[0].keys()); w.writeheader(); w.writerows(ts)
print(json.dumps(result,indent=2))
