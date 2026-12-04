#!/usr/bin/env python3
import csv, json
from datetime import datetime
from pathlib import Path
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
from matplotlib.patches import Rectangle

ROOT=Path(__file__).resolve().parent
DATA=ROOT/'BTCUSDT_4h_binance_spot.csv'
TRADES=ROOT/'results/trades.csv'
SUMMARY=ROOT/'results/summary.json'
OUT=ROOT/'results'
with DATA.open() as f:
    bars=[{'t':datetime.fromisoformat(r['open_time_utc']),'o':float(r['open']),'h':float(r['high']),'l':float(r['low']),'c':float(r['close'])} for r in csv.DictReader(f)]
with TRADES.open() as f: trades=list(csv.DictReader(f))
production=[t for t in trades if t['mode']=='Production LO: strong entry + fixed 3R']
# Pick a recent 180-bar interval containing as many production signals as possible.
ids=[min(range(len(bars)),key=lambda i:abs((bars[i]['t']-datetime.fromisoformat(t['time'])).total_seconds())) for t in production]
left=max(0,len(bars)-181);best=left;bestn=-1
for a in range(left,max(left+1,len(bars)-180)):
    n=sum(a<=i<a+180 for i in ids)
    if n>bestn:best,bestn=a,n
right=min(len(bars)-1,best+179)
view=bars[best:right+1]
fig,ax=plt.subplots(figsize=(15,8),dpi=170)
fig.patch.set_facecolor('#0b1020');ax.set_facecolor('#0b1020')
for s in ax.spines.values():s.set_color('#34415a')
ax.grid(True,color='#253047',alpha=.45,linewidth=.7)
xs=list(range(len(view)))
for i,b in enumerate(view):
    up=b['c']>=b['o'];col='#16c784' if up else '#ea3943'
    ax.vlines(i,b['l'],b['h'],color=col,linewidth=.9,zorder=2)
    bottom=min(b['o'],b['c']);height=max(abs(b['c']-b['o']),abs(b['h']-b['l'])*.006)
    ax.add_patch(Rectangle((i-.31,bottom),.62,height,facecolor=col,edgecolor=col,linewidth=.5,zorder=3))
# Plot signal balloons only; liquidity-pool zones are intentionally hidden.
visible=[]
for t in production:
    ti=min(range(len(bars)),key=lambda i:abs((bars[i]['t']-datetime.fromisoformat(t['time'])).total_seconds()))
    if not best<=ti<=right:continue
    x=ti-best;buy=t['dir']=='LONG';color='#16c784' if buy else '#ea3943';yy=view[x]['l'] if buy else view[x]['h']
    ax.annotate('BUY' if buy else 'SELL',(x,yy),xytext=(0,-23 if buy else 23),textcoords='offset points',ha='center',va='center',color='white',fontsize=8,weight='bold',bbox=dict(boxstyle='round,pad=.35',fc=color,ec='white',lw=.5),arrowprops=dict(arrowstyle='-',color=color,lw=.8),zorder=6)
    visible.append((ti,t))
# Show the three calculated R milestones for the latest visible setup.
if visible:
    ti,t=visible[-1];x=ti-best;entry=float(t['entry']);stop=float(t['stop']);direction=1 if t['dir']=='LONG' else -1;risk=abs(entry-stop)
    tps=[entry+direction*risk*k for k in (1,2,3)]
    trade_end=min(right,int(t['exit_i']))
    x_end=max(x+6,trade_end-best)
    colors=['#ffd166','#ffc857','#ffb703']
    for k,(price,color) in enumerate(zip(tps,colors),1):
        ax.hlines(price,x,min(len(view)-1,x_end),colors=color,linewidth=1.0,linestyles=(0,(3,3)),alpha=.85,zorder=1)
        ax.annotate(f'TP{k}  {price:,.1f}',(min(len(view)-1,x_end),price),xytext=(7,0),textcoords='offset points',ha='left',va='center',color='#101522',fontsize=8,weight='bold',bbox=dict(boxstyle='round,pad=.3',fc=color,ec='none'),zorder=7)
    ax.set_ylim(min(min(b['l'] for b in view),tps[-1])-(max(b['h'] for b in view)-min(b['l'] for b in view))*.04,
                max(max(b['h'] for b in view),tps[-1])+(max(b['h'] for b in view)-min(b['l'] for b in view))*.04)
ax.set_xlim(-2,len(view)+14)
ax.set_ylabel('BTC / USDT',color='#d9e2f2');ax.tick_params(colors='#aab7cc')
locs=[];labels=[]
for i in range(0,len(view),30):locs.append(i);labels.append(view[i]['t'].strftime('%d %b'))
ax.set_xticks(locs,labels)
ax.set_title('AAB LO • signal and target balloons\nBTCUSDT 4h historical illustration • strong sweep/reclaim • fixed 1R / 2R / 3R targets',loc='left',color='white',fontsize=15,weight='bold',pad=14)
ax.text(.01,.02,'Green BUY • red SELL • yellow TP1/TP2/TP3 • liquidity map hidden',transform=ax.transAxes,color='#b8c4d8',fontsize=9)
plt.tight_layout();fig.savefig(OUT/'strong_lo_price_chart.png',facecolor=fig.get_facecolor(),bbox_inches='tight');plt.close(fig)

s=json.load(open(SUMMARY))['summary']
labels=['Current\nlogic','Strong entry\n3+ touches','Strong +\nstrong targets','Very strong\n4+ touches']
keys=['Current app logic','Strong entry: >=3 touches','Strong entry+target pools: >=3 touches','Very strong: >=4 touches']
vals=[s[k]['overall'] for k in keys]
fig,axs=plt.subplots(1,2,figsize=(13,6),dpi=170)
fig.patch.set_facecolor('#0b1020')
for ax in axs:
    ax.set_facecolor('#0b1020');ax.tick_params(colors='#dbe4f3');ax.grid(axis='y',color='#34415a',alpha=.55);[sp.set_color('#34415a') for sp in ax.spines.values()]
x=range(len(labels));colors=['#74839d','#27c5a4','#55a6dc','#e9a85c']
axs[0].bar(x,[v['target_hit_pct'] for v in vals],color=colors,width=.62)
axs[0].set_xticks(list(x),labels,color='#dbe4f3');axs[0].set_ylabel('Closed trades reaching target (%)',color='#dbe4f3');axs[0].set_ylim(0,60)
for i,v in enumerate(vals):axs[0].text(i,v['target_hit_pct']+1,f"{v['target_hit_pct']:.1f}%\nn={v['closed']}",ha='center',color='white',fontsize=9)
net=[v['total_R_net_10bp_rt'] for v in vals]
axs[1].bar(x,net,color=[('#27c5a4' if q>=0 else '#ef6578') for q in net],width=.62);axs[1].axhline(0,color='#dbe4f3',linewidth=.8)
axs[1].set_xticks(list(x),labels,color='#dbe4f3');axs[1].set_ylabel('Cumulative net R (10 bp round-trip sensitivity)',color='#dbe4f3')
for i,q in enumerate(net):axs[1].text(i,q+(1.5 if q>=0 else -3),f'{q:+.1f}R',ha='center',color='white',fontsize=9)
fig.suptitle('LO strong-zone filter • historical test, BTCUSDT 4h, 2021–2026',color='white',fontsize=14,weight='bold')
fig.text(.5,.01,'Research simulation only • one exchange • stop-first when stop and target fall in the same OHLC candle',ha='center',color='#aebbd0',fontsize=8)
plt.tight_layout(rect=[0,.04,1,.93]);fig.savefig(OUT/'strong_lo_backtest_comparison.png',facecolor=fig.get_facecolor(),bbox_inches='tight');plt.close(fig)
print(OUT/'strong_lo_price_chart.png')
print(OUT/'strong_lo_backtest_comparison.png')
