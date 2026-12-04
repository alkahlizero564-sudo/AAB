#!/usr/bin/env python3
"""Historical LO target-distance experiment using Binance spot BTCUSDT 4h OHLC.

Implements the app's confirmed-pivot / sweep-and-reclaim rules, then compares:
- current: nearest opposing unswept pool if >=0.5R, otherwise 2R
- fixed 2R, 3R, 4R, 5R targets
Stop is conservatively prioritized when stop and target are both touched in one OHLC bar.
No orders are placed. Network fetches are from Binance public market-data API.
"""
import csv, json, math, os, time, urllib.parse, urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA = ROOT / 'BTCUSDT_4h_binance_spot.csv'
RESULTS = ROOT / 'results'
START = datetime(2021, 1, 1, tzinfo=timezone.utc)
END = datetime.now(timezone.utc)
URL = 'https://api.binance.com/api/v3/klines'
INTERVAL_MS = 4 * 60 * 60 * 1000


def fetch():
    if DATA.exists() and DATA.stat().st_size > 1000:
        return
    rows=[]
    start_ms=int(START.timestamp()*1000); end_ms=int(END.timestamp()*1000)
    while start_ms < end_ms:
        q=urllib.parse.urlencode({'symbol':'BTCUSDT','interval':'4h','startTime':start_ms,'endTime':end_ms,'limit':1000})
        req=urllib.request.Request(URL+'?'+q, headers={'User-Agent':'LO-research/1.0'})
        with urllib.request.urlopen(req, timeout=30) as r: batch=json.loads(r.read())
        if not batch: break
        rows.extend(batch)
        new_start=int(batch[-1][0])+INTERVAL_MS
        if new_start <= start_ms: raise RuntimeError('Binance pagination did not advance')
        start_ms=new_start
        time.sleep(0.12)
    DATA.parent.mkdir(parents=True, exist_ok=True)
    with DATA.open('w',newline='') as f:
        w=csv.writer(f,lineterminator='\n'); w.writerow(['open_time_utc','open','high','low','close','volume','close_time_utc'])
        for x in rows:
            w.writerow([datetime.fromtimestamp(x[0]/1000,timezone.utc).isoformat(),*x[1:6],datetime.fromtimestamp(x[6]/1000,timezone.utc).isoformat()])


def load():
    with DATA.open() as f:
        return [dict(t=datetime.fromisoformat(r['open_time_utc']),o=float(r['open']),h=float(r['high']),l=float(r['low']),c=float(r['close']),v=float(r['volume'])) for r in csv.DictReader(f)]


def atr(c,p=14):
    n=len(c); out=[float('nan')]*n; tr=[0.0]*n
    for i in range(1,n): tr[i]=max(c[i]['h']-c[i]['l'],abs(c[i]['h']-c[i-1]['c']),abs(c[i]['l']-c[i-1]['c']))
    if n<=p:return out
    a=sum(tr[1:p+1])/p;out[p]=a
    for i in range(p+1,n): a=(a*(p-1)+tr[i])/p;out[i]=a
    return out

class Pool:
    def __init__(self,side,price,width,idx): self.side=side;self.price=price;self.width=width;self.first=idx;self.last=idx;self.touches=1;self.swept=False
    @property
    def top(self):return self.price+self.width
    @property
    def bottom(self):return self.price-self.width


def run(c, av, mode, min_signal_touches=2, min_target_touches=2):
    # mode: (name, fallback R, minimum valid liquidity-pool distance in R); current = (current,2,.5)
    name, fallback_r, minimum_pool_r=mode
    pools=[];trades=[];active=None; n=len(c); completed_end=n-2
    def add_pivot(side,pi,price,tol):
        match=None
        for pool in reversed(pools):
            if pool.swept or pool.side!=side:continue
            if abs(pool.price-price)<=max(pool.width,tol):match=pool;break
        if match is None:pools.append(Pool(side,price,tol,pi))
        else:
            old=match.touches;match.price=(match.price*old+price)/(old+1);match.width=max(match.width,tol);match.last=pi;match.touches+=1
    for i in range(1,completed_end+1):
        had_trade=active is not None
        if active is not None:
            d=active['dir']
            stop_hit=(c[i]['l']<=active['stop']) if d>0 else (c[i]['h']>=active['stop'])
            target_hit=(c[i]['h']>=active['target']) if d>0 else (c[i]['l']<=active['target'])
            if stop_hit:
                active.update(exit_i=i,exit_reason='stop',r=-1.0);active=None
            elif target_hit:
                active.update(exit_i=i,exit_reason='target',r=abs((active['target']-active['entry'])/active['risk']));active=None
        swept=[]
        for pool in pools:
            if pool.swept or pool.touches<min_signal_touches:continue
            did=(c[i]['h']>pool.top and c[i]['c']<pool.price) if pool.side>0 else (c[i]['l']<pool.bottom and c[i]['c']>pool.price)
            if did:pool.swept=True;swept.append(pool)
        if not had_trade and active is None and swept and math.isfinite(av[i]) and av[i]>0:
            # Match the legacy baseline; prioritize strength only in the strong-entry variant.
            if min_signal_touches >= 3:
                swept.sort(key=lambda p:(-p.touches,p.width,abs(p.price-(c[i]['h'] if p.side>0 else c[i]['l']))))
            else:
                swept.sort(key=lambda p:abs(p.price-(c[i]['h'] if p.side>0 else c[i]['l'])))
            s=swept[0];d=-s.side;entry=c[i]['c'];stop=(c[i]['l']-av[i]*.20) if d>0 else (c[i]['h']+av[i]*.20);risk=abs(entry-stop)
            if risk>0:
                target_pools=[p for p in pools if not p.swept and p.touches>=min_target_touches and p.side==d and (p.price>entry if d>0 else p.price<entry)]
                target_pools.sort(key=lambda p:abs(p.price-entry))
                target=entry+d*risk*fallback_r
                # For current, min pool distance is 0.5R. Fixed target modes use a fixed RR and do not substitute nearer pools.
                if minimum_pool_r is not None:
                    eligible=[p for p in target_pools if abs(p.price-entry)>=risk*minimum_pool_r]
                    if eligible: target=eligible[0].price
                trade={'i':i,'time':c[i]['t'],'dir':d,'entry':entry,'stop':stop,'target':target,'risk':risk,'swept_pool':s.price,'pool_touches':s.touches,'pool_half_width':s.width,'mode':name}
                trades.append(trade);active=trade
        p=i-3
        if p>=3 and math.isfinite(av[p]) and av[p]>0:
            ih=il=True
            for j in range(p-3,p+4):
                if j==p:continue
                if c[j]['h']>=c[p]['h']:ih=False
                if c[j]['l']<=c[p]['l']:il=False
            tol=max(av[p]*.18,1e-12)
            if ih:add_pivot(1,p,c[p]['h'],tol)
            if il:add_pivot(-1,p,c[p]['l'],tol)
    # Mark any last open position at last completed close as unresolved/MTM, not a target hit.
    if active is not None:
        active.update(exit_i=completed_end,exit_reason='open_at_end',r=((c[completed_end]['c']-active['entry'])*active['dir']/active['risk']))
    return trades


def summarize(ts, c):
    resolved=[t for t in ts if t['exit_reason']!='open_at_end']
    wins=sum(t['exit_reason']=='target' for t in resolved); stops=sum(t['exit_reason']=='stop' for t in resolved)
    # net sensitivity: 10bp round-trip trading cost per entry notional, converted to R
    gross=sum(t['r'] for t in resolved)
    net=sum(t['r']-0.001*t['entry']/t['risk'] for t in resolved)
    ds={}
    for t in ts:ds.setdefault(str(t['time'].year),[]).append(t)
    def stats(z):
        r=[t['r'] for t in z if t['exit_reason']!='open_at_end'];n=len(r)
        reached={1:0,2:0,3:0}
        for t in z:
            if t['exit_reason']=='open_at_end':continue
            levels={r_multiple:t['entry']+t['dir']*t['risk']*r_multiple for r_multiple in reached}
            hit={r_multiple:False for r_multiple in reached}
            for j in range(t['i']+1,t['exit_i']+1):
                stop_hit=(c[j]['l']<=t['stop']) if t['dir']>0 else (c[j]['h']>=t['stop'])
                if stop_hit:break
                for r_multiple,target in levels.items():
                    target_hit=(c[j]['h']>=target) if t['dir']>0 else (c[j]['l']<=target)
                    if target_hit:hit[r_multiple]=True
            for r_multiple in reached:
                reached[r_multiple]+=int(hit[r_multiple])
        return {'signals':len(z),'closed':n,'target_hit_pct':round(100*sum(t['exit_reason']=='target' for t in z if t['exit_reason']!='open_at_end')/n,1) if n else None,'stop_pct':round(100*sum(t['exit_reason']=='stop' for t in z if t['exit_reason']!='open_at_end')/n,1) if n else None,'milestone_hit_before_stop_pct':{f'TP{k}':round(100*v/n,1) if n else None for k,v in reached.items()},'mean_R_gross':round(sum(r)/n,3) if n else None,'total_R_gross':round(sum(r),2),'total_R_net_10bp_rt':round(sum(t['r']-.001*t['entry']/t['risk'] for t in z if t['exit_reason']!='open_at_end'),2),'open_at_end':sum(t['exit_reason']=='open_at_end' for t in z)}
    return stats(ts),{year:stats(z) for year,z in sorted(ds.items())}


def main():
    fetch();c=load();av=atr(c)
    RESULTS.mkdir(parents=True,exist_ok=True)
    modes=[('Current app logic',2.0,.5,2,2),('Pool target >=2R / fallback 2R',2.0,2.0,2,2),('Pool target >=3R / fallback 3R',3.0,3.0,2,2),('Pool target >=4R / fallback 4R',4.0,4.0,2,2),('Fixed 2R',2.0,None,2,2),('Fixed 3R',3.0,None,2,2),('Fixed 4R',4.0,None,2,2),('Fixed 5R',5.0,None,2,2),('Strong entry: >=3 touches',2.0,.5,3,2),('Strong entry+target pools: >=3 touches',2.0,.5,3,3),('Very strong: >=4 touches',2.0,.5,4,4),('Strong >=3 + pool target >=2R / fallback 2R',2.0,2.0,3,3),('Strong >=3 + pool target >=3R / fallback 3R',3.0,3.0,3,3),('Strong >=3 + pool target >=4R / fallback 4R',4.0,4.0,3,3),('Production LO: strong entry + fixed 3R',3.0,None,3,2)]
    alltr=[];summary={}
    for name,fallback_r,min_pool_r,min_signal_touches,min_target_touches in modes:
        mode=(name,fallback_r,min_pool_r)
        ts=run(c,av,mode,min_signal_touches,min_target_touches);alltr+=ts;summary[name]={'min_signal_touches':min_signal_touches,'min_target_touches':min_target_touches,'overall':summarize(ts,c)[0],'by_entry_year':summarize(ts,c)[1]}
    with (RESULTS/'trades.csv').open('w',newline='') as f:
        fields=['mode','time','dir','entry','stop','target','risk','swept_pool','pool_touches','pool_half_width','exit_i','exit_time','exit_reason','r']
        w=csv.DictWriter(f,fieldnames=fields,lineterminator='\n');w.writeheader()
        for t in alltr:
            i=t.get('exit_i',len(c)-2);w.writerow({'mode':t['mode'],'time':t['time'].isoformat(),'dir':'LONG' if t['dir']>0 else 'SHORT','entry':t['entry'],'stop':t['stop'],'target':t['target'],'risk':t['risk'],'swept_pool':t['swept_pool'],'pool_touches':t['pool_touches'],'pool_half_width':t['pool_half_width'],'exit_i':i,'exit_time':c[i]['t'].isoformat(),'exit_reason':t['exit_reason'],'r':t['r']})
    manifest={'source':'Binance Spot REST API /api/v3/klines','url':'https://api.binance.com/api/v3/klines','symbol':'BTCUSDT','market':'spot','interval':'4h','retrieved_utc':datetime.now(timezone.utc).isoformat(),'data_start_utc':c[0]['t'].isoformat(),'last_received_bar_open_utc':c[-1]['t'].isoformat(),'last_processed_bar_open_utc':c[-2]['t'].isoformat(),'last_processed_bar_close_utc':(c[-2]['t'].timestamp()+INTERVAL_MS/1000-0.001),'received_rows':len(c),'processed_rows':len(c)-1,'adjustment':'raw spot OHLCV; no corporate actions applicable','limitations':'single exchange; hypothetical full-size fills; OHLC path ambiguity resolved stop-first; no partial fills; 10bp round-trip cost sensitivity only; no benchmark','summary':summary}
    (RESULTS/'summary.json').write_text(json.dumps(manifest,indent=2))
    print(json.dumps(manifest,indent=2))
if __name__=='__main__':main()
