#!/usr/bin/env python3
"""AOR multi-asset historical backtest.

Faithfully ports the current Dart AOR signal construction, then simulates
next-bar-open entries and stop/target exits. It compares trend modes and RR
values across Binance spot 4h OHLCV data. No orders are placed.
"""
import csv, json, math, time, urllib.parse, urllib.request
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent
DATA_DIR = OUT / 'data'
RESULTS = OUT / 'results'
API = 'https://api.binance.com/api/v3/klines'
SYMBOLS = ['BTCUSDT', 'ETHUSDT', 'SOLUSDT', 'BNBUSDT']
INTERVAL = '4h'
START_MS = int(datetime(2021, 1, 1, tzinfo=timezone.utc).timestamp() * 1000)
BAR_MS = 4 * 60 * 60 * 1000
COST_RT = 0.001  # 10 bps round-trip, converted to R using entry/risk

@dataclass
class C:
    t: datetime; o: float; h: float; l: float; c: float; v: float

@dataclass
class S:
    i: int; d: int; zone_i: int; trend: int; structure: int
    entry_close: float; stop_from_close: float


def fetch(symbol):
    path = DATA_DIR / f'{symbol}_{INTERVAL}.csv'
    if path.exists() and path.stat().st_size > 1000:
        return
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    rows = []; start = START_MS; end = int(datetime.now(timezone.utc).timestamp()*1000)
    while start < end:
        q = urllib.parse.urlencode({'symbol':symbol,'interval':INTERVAL,'startTime':start,'endTime':end,'limit':1000})
        req = urllib.request.Request(API+'?'+q, headers={'User-Agent':'AOR-backtest/1.0'})
        with urllib.request.urlopen(req, timeout=40) as r:
            batch = json.loads(r.read())
        if not batch: break
        rows.extend(batch)
        nxt = int(batch[-1][0]) + BAR_MS
        if nxt <= start: raise RuntimeError('pagination did not advance')
        start = nxt
        time.sleep(0.10)
    with path.open('w', newline='') as f:
        w=csv.writer(f, lineterminator='\n')
        w.writerow(['open_time_utc','open','high','low','close','volume','close_time_utc'])
        for x in rows:
            w.writerow([datetime.fromtimestamp(x[0]/1000,timezone.utc).isoformat(),*x[1:6],datetime.fromtimestamp(x[6]/1000,timezone.utc).isoformat()])


def load(symbol):
    with (DATA_DIR/f'{symbol}_{INTERVAL}.csv').open() as f:
        return [C(datetime.fromisoformat(r['open_time_utc']),float(r['open']),float(r['high']),float(r['low']),float(r['close']),float(r['volume'])) for r in csv.DictReader(f)]


def atr(c, p=14):
    out=[math.nan]*len(c); tr=[0.0]*len(c)
    for i in range(1,len(c)):
        tr[i]=max(c[i].h-c[i].l, abs(c[i].h-c[i-1].c), abs(c[i].l-c[i-1].c))
    if len(c)<=p:return out
    a=sum(tr[1:p+1])/p;out[p]=a
    for i in range(p+1,len(c)):
        a=(a*(p-1)+tr[i])/p;out[i]=a
    return out


def ema(v,p=200):
    out=[math.nan]*len(v)
    if len(v)<p:return out
    e=sum(v[:p])/p;out[p-1]=e;k=2/(p+1)
    for i in range(p,len(v)):
        e=v[i]*k+e*(1-k);out[i]=e
    return out


def signals(c, mode, min_fvg=0.15, bos=20, sweep_lb=12, pool_lb=5, min_depth=0.05):
    # mode: none, ema, structure, strict
    n=len(c); av=atr(c); em=ema([x.c for x in c]); zones=[]; seen=set(); out=[]
    first=max(16,bos+2); end=n-1
    def cat(i):
        x=av[i]
        return x if math.isfinite(x) and x>0 else max(c[i].h-c[i].l,0.0)
    def sweep(d,k):
        start=max(first,k-sweep_lb)
        for s in range(k-1,start-1,-1):
            fr=max(0,s-pool_lb)
            if s-fr<2:continue
            ph=max(x.h for x in c[fr:s]); pl=min(x.l for x in c[fr:s]); sa=cat(s)
            if d>0:
                if pl-c[s].l>=min_depth*sa and c[s].l<pl and c[s].c>pl:return s
            else:
                if c[s].h-ph>=min_depth*sa and c[s].h>ph and c[s].c<ph:return s
        return None
    def structure(i):
        highs=[];lows=[];last=i-2
        if last<2:return 0
        for p in range(2,last+1):
            hi=lo=True
            for j in range(p-2,p+3):
                if j==p:continue
                if c[j].h>=c[p].h:hi=False
                if c[j].l<=c[p].l:lo=False
            if hi:highs.append(c[p].h)
            if lo:lows.append(c[p].l)
        if len(highs)>=2 and len(lows)>=2:
            if highs[-1]>highs[-2] and lows[-1]>lows[-2]:return 1
            if highs[-1]<highs[-2] and lows[-1]<lows[-2]:return -1
        return 0
    def trend(i):
        if i>=len(em) or not math.isfinite(em[i]):return 0
        return 1 if c[i].c>em[i] else (-1 if c[i].c<em[i] else 0)
    for i in range(first,end):
        cur=c[i]; an=cat(i)
        for z in zones:
            if z['dead']:continue
            if i-z['born']>100:z['dead']=True;continue
            if (cur.c<z['bot']) if z['d']>0 else (cur.c>z['top']):z['dead']=True;continue
            if cur.l>z['top'] or cur.h<z['bot']:continue
            z['dead']=True; mid=(z['top']+z['bot'])/2
            rej=(cur.c>cur.o and cur.c>=mid) if z['d']>0 else (cur.c<cur.o and cur.c<=mid)
            if not rej or an<=0:continue
            entry=cur.c; stop=z['bot']-.15*an if z['d']>0 else z['top']+.15*an
            risk=(entry-stop)*z['d']
            if risk<=0 or risk>4*an:continue
            tr=trend(i); st=structure(i)
            ok=(mode=='none' or (mode=='ema' and tr==z['d']) or (mode=='structure' and st==z['d']) or (mode=='strict' and tr==z['d'] and st==z['d']))
            if ok:out.append(S(i,z['d'],z['src'],tr,st,entry,stop))
        zones=[z for z in zones if not z['dead']]
        k=i-1
        if k<bos or not math.isfinite(av[k]) or av[k]<=0:continue
        body=abs(c[k].c-c[k].o)
        if body<1.2*av[k]:continue
        ph=max(x.h for x in c[k-bos:k]);pl=min(x.l for x in c[k-bos:k])
        d=1 if c[k].c>c[k].o and c[k].c>ph else (-1 if c[k].c<c[k].o and c[k].c<pl else 0)
        if not d or sweep(d,k) is None:continue
        fa=cat(i)
        bull=c[i].l>c[k-1].h and c[i].l-c[k-1].h>=min_fvg*fa
        bear=c[i].h<c[k-1].l and c[k-1].l-c[i].h>=min_fvg*fa
        if (d>0 and not bull) or (d<0 and not bear):continue
        for j in range(k-1,max(-1,k-6),-1):
            opp=(c[j].c<c[j].o) if d>0 else (c[j].c>c[j].o)
            if not opp:continue
            key=j*2+(1 if d>0 else 0)
            if key not in seen:
                seen.add(key);zones.append({'born':i,'d':d,'src':j,'top':c[j].h,'bot':c[j].l,'dead':False})
            break
    return out


def simulate(c, sigs, rr):
    # One position at a time. Signal close -> next bar open; stop uses zone-derived level,
    # risk is recalculated from actual next-open fill. Stop wins if both touched in a bar.
    trades=[]; next_free=0
    for s in sigs:
        i=s.i+1
        if i>=len(c)-1 or i<next_free:continue
        entry=c[i].o; stop=s.stop_from_close + (entry-s.entry_close)
        risk=(entry-stop)*s.d
        if risk<=0:continue
        target=entry+s.d*rr*risk
        exit_i=None; reason=None; r=None
        for j in range(i,len(c)-1):
            stop_hit=c[j].l<=stop if s.d>0 else c[j].h>=stop
            tp_hit=c[j].h>=target if s.d>0 else c[j].l<=target
            if stop_hit:
                exit_i=j;reason='stop';r=-1.0;break
            if tp_hit:
                exit_i=j;reason='target';r=rr;break
        if exit_i is None:
            exit_i=len(c)-2;reason='open_end';r=(c[exit_i].c-entry)*s.d/risk
        cost=COST_RT*entry/risk
        trades.append({'signal_i':s.i,'entry_i':i,'exit_i':exit_i,'time':c[i].t.isoformat(),'dir':s.d,'entry':entry,'stop':stop,'target':target,'risk':risk,'rr':rr,'reason':reason,'r_gross':r,'r_net':r-cost,'trend':s.trend,'structure':s.structure})
        next_free=exit_i+1 if reason!='open_end' else len(c)
    return trades


def metrics(ts, nbar, split_i):
    closed=[t for t in ts if t['reason']!='open_end']
    def one(xs):
        rs=[t['r_net'] for t in xs]; gross_win=sum(x for x in rs if x>0); gross_loss=-sum(x for x in rs if x<0)
        eq=0;peak=0;dd=0
        for x in rs:
            eq+=x;peak=max(peak,eq);dd=max(dd,peak-eq)
        return {'trades':len(xs),'wins':sum(x>0 for x in rs),'win_rate_pct':round(100*sum(x>0 for x in rs)/len(xs),2) if xs else None,'total_R_net':round(sum(rs),4),'avg_R_net':round(sum(rs)/len(rs),4) if rs else None,'profit_factor':round(gross_win/gross_loss,3) if gross_loss else (None if not gross_win else 'inf'),'max_drawdown_R':round(dd,4),'max_consecutive_losses':max_loss(xs),'target_count':sum(t['reason']=='target' for t in xs),'stop_count':sum(t['reason']=='stop' for t in xs)}
    return {'all':one(closed),'in_sample':one([t for t in closed if t['entry_i']<split_i]),'out_of_sample':one([t for t in closed if t['entry_i']>=split_i]),'open_end':sum(t['reason']=='open_end' for t in ts),'bars':nbar,'split_index':split_i}

def max_loss(ts):
    m=x=0
    for t in ts:
        if t['r_net']<0:x+=1;m=max(m,x)
        else:x=0
    return m


def main():
    for sym in SYMBOLS: fetch(sym)
    RESULTS.mkdir(parents=True,exist_ok=True)
    modes=['none','ema','structure','strict']
    fvg_versions=[('standard',0.15),('looser',0.05)]
    rrs=[1.0,1.5,2.0,3.0]
    rows=[]; alltr=[]; manifest={}
    for sym in SYMBOLS:
        c=load(sym); split=int(len(c)*0.70); manifest[sym]={'rows':len(c),'start':c[0].t.isoformat(),'last_received':c[-1].t.isoformat()}
        for mode in modes:
            for fv, fvg in fvg_versions:
                sig=signals(c,mode,min_fvg=fvg)
                for rr in rrs:
                    ts=simulate(c,sig,rr); met=metrics(ts,len(c),split)
                    name=f'{mode}_{fv}_RR{rr:g}'
                    rows.append({'symbol':sym,'variant':name,'mode':mode,'fvg_atr':fvg,'rr':rr,'signals':len(sig),**{f'all_{k}':v for k,v in met['all'].items()},**{f'oos_{k}':v for k,v in met['out_of_sample'].items()}})
                    for t in ts:
                        alltr.append({'symbol':sym,'variant':name,**t})
    with (RESULTS/'metrics.csv').open('w',newline='') as f:
        fields=list(rows[0].keys());w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(rows)
    with (RESULTS/'trades.csv').open('w',newline='') as f:
        fields=list(alltr[0].keys());w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(alltr)
    manifest.update({'source':'Binance Spot REST API /api/v3/klines','url':API,'interval':INTERVAL,'retrieved_utc':datetime.now(timezone.utc).isoformat(),'cost_model':'0.10% round-trip converted to R; no leverage; one open position at a time; next-bar-open entry; stop-first on same OHLC bar','rules':'Exact current Dart AOR port; modes vary only trend/structure alignment; target RR varies; standard FVG=0.15 ATR, looser=0.05 ATR','split':'70% chronological in-sample / 30% out-of-sample','limitations':'single exchange spot OHLC; no spread/order-book/partial fills; OHLC path ambiguity uses stop-first; signals are hypothetical; not financial advice'})
    (RESULTS/'manifest.json').write_text(json.dumps(manifest,indent=2))
    print(json.dumps({'manifest':manifest,'top_oos':sorted(rows,key=lambda x:(-float(x['oos_total_R_net']),-float(x['oos_profit_factor']) if isinstance(x['oos_profit_factor'],(int,float)) else 0))[:20]},indent=2))

if __name__=='__main__':main()
