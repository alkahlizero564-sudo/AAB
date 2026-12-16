import 'dart:math' as math;
import '../models.dart';

/// Phase Field is a candle-shape/participation state model, not a moving-average
/// crossover. It combines normalized auction geometry with a decaying memory.
class PhaseTrade {
  final int signalIndex, entryIndex, direction, exitIndex;
  final double entry, stop, tp1, tp2, tp3, resultR;
  const PhaseTrade({required this.signalIndex,required this.entryIndex,required this.direction,
    required this.entry,required this.stop,required this.tp1,required this.tp2,required this.tp3,
    this.exitIndex=-1,this.resultR=0});
  bool get isBuy => direction > 0;
}

class PhaseStats {
  final int trades,wins;
  final double netR,winRate,maxDrawdownR;
  const PhaseStats(this.trades,this.wins,this.netR,this.winRate,this.maxDrawdownR);
}

class PhaseResult {
  final List<double> field;
  final List<int> state;
  final List<PhaseTrade> trades;
  final PhaseTrade? latest;
  final PhaseStats stats;
  const PhaseResult(this.field,this.state,this.trades,this.latest,this.stats);
}

double _clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
double _tanh(double x) {
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

/// Builds a causal market-state field. Every value at index i uses candles <= i.
PhaseResult buildPhaseField(List<Candle> c) {
  const atrFast = 7, atrSlow = 28, memory = 0.74;
  const trigger = 0.46, stopAtr = 1.4;
  final n=c.length, field=List<double>.filled(c.length,0), state=List<int>.filled(c.length,0);
  final atr=List<double>.filled(n,0), trades=<PhaseTrade>[];
  var mem=0.0, energyBase=0.0, volBase=0.0;
  for(var i=0;i<n;i++){
    final b=c[i], range=math.max(b.high-b.low, 1e-12);
    final prev=i>0?c[i-1].close:b.close;
    final tr=math.max(range,math.max((b.high-prev).abs(),(b.low-prev).abs()));
    atr[i]=i==0?tr:(atr[i-1]* (atrSlow-1)+tr)/atrSlow;
    final body=(b.close-b.open)/range;
    final closeLocation=2*((b.close-b.low)/range)-1;
    final upper=(b.high-math.max(b.open,b.close))/range;
    final lower=(math.min(b.open,b.close)-b.low)/range;
    final rejection=lower-upper;
    final signedFlow=b.hasFlow?(2*b.buyVol-b.volume)/b.volume:
        (b.close>=b.open?1.0:-1.0)*math.sqrt((b.volume+1)/(volBase+1)).clamp(0.25,2.0).toDouble();
    volBase=i==0?b.volume:volBase*0.94+b.volume*0.06;
    final shape=0.38*body+0.34*closeLocation+0.18*rejection+0.10*signedFlow;
    final shortVol=i>=atrFast?atr.sublist(i-atrFast+1,i+1).reduce((a,b)=>a+b)/atrFast:atr[i];
    final longVol=atr[i];
    final compression=(shortVol/(longVol+1e-12)).clamp(0.35,2.5).toDouble();
    final participation=(b.volume/(volBase+1e-12)).clamp(0.35,2.5).toDouble();
    final impulse=_tanh(shape*participation/(0.55+0.45*compression));
    final shock=(tr/(atr[i]+1e-12)).clamp(0.0,3.0).toDouble();
    // Memory stores directional auction pressure; shocks reduce stale conviction.
    mem=memory*mem+(1-memory)*impulse;
    mem*=1-(0.10*_clamp01((shock-1.0)/2.0));
    final balance= _tanh((body-rejection)*0.35);
    final value=_tanh(1.55*mem+0.30*impulse-0.12*balance);
    field[i]=value;
    state[i]=value>0.12?1:(value< -0.12?-1:0);
    if(i<atrSlow || i>=n-1 || atr[i]<=0)continue;
    final buy=value>=trigger && field[i-1]<trigger && impulse>0.12;
    final sell=value<=-trigger && field[i-1]>-trigger && impulse< -0.12;
    if(!buy&&!sell)continue;
    final d=buy?1:-1, entryIndex=i+1, entry=c[entryIndex].open, risk=atr[i]*stopAtr;
    trades.add(PhaseTrade(signalIndex:i,entryIndex:entryIndex,direction:d,entry:entry,
      stop:entry-d*risk,tp1:entry+d*risk,tp2:entry+d*risk*2,tp3:entry+d*risk*3));
  }

  // Conservative one-position-at-a-time historical test, TP1 baseline, stop-first.
  final closed=<PhaseTrade>[];
  var busy=-1,wins=0,net=0.0,peak=0.0,dd=0.0;
  for(final t in trades){
    if(t.entryIndex<=busy)continue;
    var exit=-1;var result=0.0;
    for(var j=t.entryIndex;j<n;j++){
      final bar=c[j];
      final stop=t.isBuy?bar.low<=t.stop:bar.high>=t.stop;
      final target=t.isBuy?bar.high>=t.tp1:bar.low<=t.tp1;
      if(stop){exit=j;result=-1;break;}
      if(target){exit=j;result=1;break;}
    }
    if(exit<0)continue;
    final done=PhaseTrade(signalIndex:t.signalIndex,entryIndex:t.entryIndex,direction:t.direction,
      entry:t.entry,stop:t.stop,tp1:t.tp1,tp2:t.tp2,tp3:t.tp3,exitIndex:exit,resultR:result);
    closed.add(done);busy=exit;net+=result;if(result>0)wins++;
    peak=math.max(peak,net).toDouble();dd=math.max(dd,peak-net);
  }
  final count=closed.length;
  return PhaseResult(field,state,closed,trades.isEmpty?null:trades.last,
    PhaseStats(count,wins,net,count==0?0:wins/count,dd));
}
