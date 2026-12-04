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
strong=[t for t in trades if t['mode']=='Strong entry: >=3 touches']
# Pick a 180-bar interval containing the most strong setups.
ids=[min(range(len(bars)),key=lambda i:abs((bars[i]['t']-datetime.fromisoformat(t['time'])).total_seconds())) for t in strong]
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
    up=b['c']>=b['o'];col='#27c5a4' if up else '#ef6578'
    ax.vlines(i,b['l'],b['h'],color=col,linewidth=.9,zorder=2)
    bottom=min(b['o'],b['c']);height=max(abs(b['c']-b['o']),abs(b['h']-b['l'])*.006)
    ax.add_patch(Rectangle((i-.31,bottom),.62,height,facecolor=col,edgecolor=col,linewidth=.5,zorder=3))
# Strong trade setups and level marks.
for t in strong:
    ti=min(range(len(bars)),key=lambda i:abs((bars[i]['t']-datetime.fromisoformat(t['time'])).total_seconds()))
    if not best<=ti<=right:continue
    x=ti-best;buy=t['dir']=='LONG';color='#27c5a4' if buy else '#ef6578'
    price=float(t['swept_pool']);width=float(t['pool_half_width']);
    ax.fill_between([max(0,x-18),min(len(view)-1,x+8)],[price-width]*2,[price+width]*2,color=color,alpha=.16,zorder=1)
    marker='^' if buy else 'v';yy=view[x]['l'] if buy else view[x]['h']
    ax.scatter([x],[yy],marker=marker,s=100,color=color,edgecolor='white',linewidth=.6,zorder=5)
    ax.annotate(('BUY' if buy else 'SELL')+' • '+str(t['pool_touches'])+' taps',(x,yy),xytext=(5,14 if buy else -23),textcoords='offset points',color='white',fontsize=8,weight='bold',bbox=dict(boxstyle='round,pad=.25',fc=color,ec='none',alpha=.9),zorder=6)
    for level,label,ls in [(float(t['entry']),'Entry','-'),(float(t['stop']),'Stop','--'),(float(t['target']),'Target','-.')]:
        ax.hlines(level,x,min(len(view)-1,max(x+5,int(t['exit_i'])-best)),colors={'Entry':'#d5dde9','Stop':'#ff6678','Target':'#7ee081'}[label],linewidth=.75,linestyles=ls,alpha=.72,zorder=1)
ax.set_xlim(-2,len(view)+2)
ax.set_ylabel('BTC / USDT',color='#d9e2f2');ax.tick_params(colors='#aab7cc')
ax.xaxis.set_major_locator(mdates.DayLocator(interval=5));ax.xaxis.set_major_formatter(mdates.DateFormatter('%d %b'))
# Set date tick locations on actual bar positions.
locs=[];labels=[]
for i in range(0,len(view),30):locs.append(i);labels.append(view[i]['t'].strftime('%d %b'))
ax.set_xticks(locs,labels)
ax.set_title('AAB LO • Strong-zone prototype (3+ confirmed touches)\nHistorical Binance BTCUSDT 4h candles • entry signals are illustrative, not a live feed',loc='left',color='white',fontsize=15,weight='bold',pad=14)
ax.text(.01,.02,'Pink/teal band = swept liquidity zone • BUY follows SSL sweep • SELL follows BSL sweep',transform=ax.transAxes,color='#b8c4d8',fontsize=9)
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
