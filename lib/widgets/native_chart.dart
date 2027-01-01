import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../analysis/sr_levels.dart';
import '../analysis/king_indicator.dart';
import '../analysis/aab_algo.dart';
import '../analysis/d_indicator.dart';
import '../analysis/epro_indicator.dart';
import '../analysis/fr_indicator.dart';
import '../analysis/we_indicator.dart';
import '../analysis/ss_indicator.dart';
import '../analysis/nx_indicator.dart';
import '../analysis/w_indicator.dart';
import '../analysis/t_indicator.dart';
import '../analysis/hx_indicator.dart';
import '../analysis/is_indicator.dart';
import '../analysis/gf_indicator.dart';
import '../analysis/poc_indicator.dart';
import '../analysis/lo_indicator.dart';
import '../analysis/quantum_indicator.dart';
import '../analysis/smc_indicator.dart';
import '../analysis/or_flow_indicator.dart';
import '../analysis/alka.dart';
import '../analysis/st_indicator.dart';
import '../analysis/star_indicator.dart';
import '../analysis/zero_one.dart';
import '../analysis/sm_indicator.dart';
import '../analysis/all_indicator.dart';
import '../analysis/forecast.dart';
import '../analysis/mtf.dart';
import '../analysis/fz_indicator.dart';
import '../analysis/vote_indicator.dart';
import '../analysis/trend_zone.dart';
import '../analysis/aor_indicator.dart';
import '../analysis/am_indicator.dart';
import '../analysis/nova_indicator.dart';
import '../analysis/edge_core_indicator.dart';
import '../analysis/cd_indicator.dart';
import '../analysis/q_indicator.dart';
import '../analysis/q_model.dart' show qH;
import '../analysis/tr_indicator.dart';
import '../analysis/tp_indicator.dart';
import '../analysis/an0_indicator.dart';
import '../analysis/z_indicator.dart' show ZResult;
import '../analysis/z_dots.dart';
import '../analysis/indicators.dart';
import '../analysis/rsi_grade.dart';
import '../analysis/za_indicator.dart' show zaProfileForTimeframe;
import '../analysis/almaestro.dart';
import '../analysis/kae_indicator.dart';
import '../models.dart';
import '../theme.dart';

class ChartLayers {
  bool fib = false,
      vp = false,
      poc = false,
      zones = false,
      vwap = false,
      levels = false,
      ce = false;
  bool sigs = false, fc = false, pats = false, ema = false;
  bool hh = false; // HH: خط مركب يجمع Zero-Lag وVolatility وPredictive
  bool gf = false; // GF: EPRO + HH + FR مع كسر هيكل مؤكد ومستويات الصفقة
  bool algo =
      false; // مؤشر AAB Algo: تلوين الشموع + خط الاتجاه + مناطق الانعكاس
  bool elgo =
      false; // Edge Algo: مراحل السوق وإشارات الشراء/البيع ومستويات الصفقة
  bool d = false; // D: EPRO + اختراق مؤكد + إشارات ومستويات ATR
  bool tr = false; // TR: BOS + FVG + إعادة الاختبار + Protected High/Low
  bool tp = false; // TP: بنية السوق + العرض/الطلب + دخول ووقف وهدف 4R
  bool an0 = false; // AN0: انتقائي، شراء/بيع بعد إعادة اختبار مؤكدة
  bool aor =
      false; // AOR: إشارة مستقلة بعد كسر الهيكل وإعادة اختبار الأوردر بلوك
  bool am = false; // AM: CRT + مناطق العرض والطلب وسحب نطاق الشمعة
  bool epro = false; // EPRO: المتوسط المتكيف
  bool fr = false; // FR: خط واحد، أخضر فوق EPRO وأحمر تحته، بلا علامات
  bool we = false; // WE: خط متحرك يتغير لونه بين الصعود والهبوط
  bool ss = false; // SS: إشارات بيع وشراء نظيفة بأسهم متوهجة بدون زحمة
  bool nx = false; // NX: مسار المنشور الطيفي المتنفس وبوابات الألماس
  bool w = false; // W: خطان متحركان (أخضر وأحمر) من HH وFR وEPRO
  bool hx = false; // HX: خطان متحركان (أخضر وأحمر) من HH وFR وEPRO وإشارات تقاطع
  bool isLine = false; // IS: خطان متحركان (أخضر سريع + أحمر مرجعي) من HH وFR وEPRO
  bool po = false; // PO: خط POC متحرك مع إشارات إعادة الاختبار
  bool nova = false; // NOVA FLOW: قناة مستمرة للتوازن والضغط
  bool edgeCore = false; // GH v14: زخم مطبّع بالتذبذب مع فلترة أقوى
  bool cd = false; // CD: اتجاه شمعة اليوم ثم دخول من الفريم الأصغر
  bool lo = false; // LO: مناطق السيولة وسحب القمم/القيعان المتقاربة
  bool quantum = false; // Quantum Structure: اتجاه + سيولة + هيكل + توافق
  bool or = false; // OR: SMC — سحب السيولة + BOS + OB/FVG
  bool orFlow = false; // OR Flow: الحزام البصري + لوحة الضغط السفلية
  bool alka =
      false; // مؤشر Alka: شموع الانعكاس عند الدعم/المقاومة و Volume Profile
  bool all = false; // مؤشر ALL: دمج AAB و Alka + فلتر الشمعة الصغيرة
  bool mp = false; // مؤشر Mp: دمج مؤشراتنا الأربعة (ALL + 0.1) — الأقوى
  bool mp2 = false; // مؤشر Mp2: Mp مع فلتر 0.85 ATR لإشارات 0.1
  bool prime = false; // AAB Prime Adaptive
  bool dm = false; // مؤشر DM: خاص بالذهب (Mp مع الترند اليومي في السوق الهادئ)
  bool star = false; // مؤشر النجوم: كل إشارات Mp مع نجوم بعدد المؤشرات الموافقة (SM و KM و ST و DM)
  bool st = false; // مؤشر ST: إشارات Mp عالية الثقة حسب النموذج المتعلّم
  bool km = false; // مؤشر KM: إشارات SM في السوق الهادئ (الأدق، صفقات قليلة)
  bool sm =
      false; // مؤشر SM: إشارات Mp التي يوافقها شريط المتوسطات + رسم الشريط
  bool zero = false; // مؤشر 0.1: مصيدة سيولة + شمعة رفض (أزرق شراء، أصفر بيع)
  bool vol = true; // أعمدة الحجم أسفل الشارت
  bool sr = false; // مستويات الدعم والمقاومة (زر في أعلى الشارت)
  bool lt = false; // مؤشر LT بعيد المدى (يُرسم على الفريم اليومي)
  bool pq = false; // مؤشر PQ: النجوم + SM + Alka
  bool king = false; // مؤشر King: ذكاء اصطناعي
  bool aiak = false; // مؤشر AK: توصيات AAB في أعلى 15% حسب King
  bool q = false; // مؤشر Q: خريطة الاحتمالات للـ 12 شمعة القادمة
  bool tz = false; // منطقة الاتجاه: خلفية خضراء (قمم وقيعان صاعدة) / حمراء (هابطة) / بدون لون (متذبذب)
  bool vote = false; // الإجماع: 5 مؤشرات أو أكثر من 7 متفقة — شراء/بيع مع نجوم
  bool fz = false; // FZ: مناطق الفيبوناتشي (خضراء/حمراء) + شراء/بيع عند الارتداد أو الكسر
  bool fast = false; // Fast: King أعلى 50% من 5m و15m و1h — إشارات كثيرة
  bool mtf = false; // King متعدد الفريمات (5m و15m و1h): علامات شراء/بيع فقط
  bool zz = false; // مؤشر Z: تحليل الشارت واتجاه الشراء/البيع مع الدخول والوقف والأهداف
  bool za = false; // مؤشر ZA: عبور الإغلاق مع بوابة الاتجاه وفق ملف الفريم.
  bool maestro = false; // المايسترو: Flow Core v8 مع خريطة Entry/SL/TP
  bool wa = false; // WA (KAE): مؤشر الامتصاص والتمدد الحركي
  bool t = false; // T: مؤشر سحب السيولة والارتداد مع أهداف TP1/TP2 ووقف بنيوي
  bool structureDots = true; // عرض نقاط انتقال هيكل السوق
  bool rsiGrade7 = true; // إشارات RSI السريع بدرجات A–E
  String type = 'candle'; // candle | ha (Heikin Ashi) | line
  String sub = 'rsi'; // none | rsi | macd | macd_fast — اللوحة السفلية

  /// حفظ/استرجاع اختيار المستخدم (آخر مؤشرات وطبقات مستخدمة).
  Map<String, Object> toJson() => {
    'fib': fib,
    'vp': vp,
    'poc': poc,
    'zones': zones,
    'vwap': vwap,
    'levels': levels,
    'ce': ce,
    'sigs': sigs,
    'fc': fc,
    'pats': pats,
    'ema': ema,
    'hh': hh,
    'gf': gf,
    'po': po,
    'algo': algo,
    'elgo': elgo,
    'd': d,
    'tr': tr,
    'tp': tp,
    'an0': an0,
    'aor': aor,
    'am': am,
    'nova': nova,
    'edgeCore': edgeCore,
    'cd': cd,
    'epro': epro,
    'fr': fr,
    'we': we,
    'ss': ss,
    'nx': nx,
    'w': w,
    'hx': hx,
    'is': isLine,
    'lo': lo,
    'quantum': quantum,
    'or': or,
    'orFlow': orFlow,
    'alka': alka,
    'all': all,
    'mp': mp,
    'mp2': mp2,
    'prime': prime,
    'dm': dm,
    'star': star,
    'st': st,
    'km': km,
    'sm': sm,
    'zero': zero,
    'vol': vol,
    'sr': sr,
    'lt': lt,
    'pq': pq,
    'king': king,
    'aiak': aiak,
    'q': q,
    'tz': tz,
    'vote': vote,
    'fz': fz,
    'fast': fast,
    'mtf': mtf,
    'zz': zz,
    'za': za,
    'maestro': maestro,
    'wa': wa,
    't': t,
    'structureDots': structureDots,
    'rsiGrade7': rsiGrade7,
    'type': type,
    'sub': sub,
  };
  void fromJson(Map<String, dynamic> j) {
    bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    fib = b('fib', fib);
    vp = b('vp', vp);
    poc = b('poc', poc);
    zones = b('zones', zones);
    vwap = b('vwap', vwap);
    levels = b('levels', levels);
    ce = b('ce', ce);
    sigs = b('sigs', sigs);
    fc = b('fc', fc);
    pats = b('pats', pats);
    ema = b('ema', ema);
    hh = b('hh', hh);
    gf = b('gf', gf);
    po = b('po', po);
    algo = b('algo', algo);
    elgo = b('elgo', elgo);
    d = b('d', d);
    tr = b('tr', tr);
    tp = b('tp', tp);
    an0 = b('an0', an0);
    aor = b('aor', aor);
    am = b('am', am);
    nova = b('nova', nova);
    edgeCore = b('edgeCore', edgeCore);
    cd = b('cd', cd);
    epro = b('epro', epro);
    fr = b('fr', b('xpro', fr));
    we = b('we', we);
    ss = b('ss', ss);
    nx = b('nx', nx);
    w = b('w', w);
    hx = b('hx', hx);
    isLine = b('is', isLine);
    lo = b('lo', lo);
    quantum = b('quantum', quantum);
    or = b('or', or);
    orFlow = b('orFlow', orFlow);
    alka = b('alka', alka);
    all = b('all', all);
    mp = b('mp', mp);
    mp2 = b('mp2', mp2);
    prime = b('prime', prime);
    dm = b('dm', dm);
    star = b('star', star);
    st = b('st', st);
    km = b('km', km);
    sm = b('sm', sm);
    zero = b('zero', zero);
    vol = b('vol', vol);
    sr = b('sr', sr);
    lt = b('lt', lt);
    pq = b('pq', pq);
    king = b('king', king);
    aiak = b('aiak', aiak);
    q = b('q', q);
    tz = b('tz', tz);
    vote = b('vote', vote);
    fz = b('fz', fz);
    fast = b('fast', fast);
    mtf = b('mtf', mtf);
    zz = b('zz', zz);
    za = b('za', za);
    maestro = b('maestro', maestro);
    wa = b('wa', wa);
    t = b('t', t);
    structureDots = b('structureDots', structureDots);
    // ترقية إعداد قديم: فعّل النسخة السريعة مرة عند إزالة خيار التقليدي.
    rsiGrade7 = j.containsKey('rsiGrade14') ? true : b('rsiGrade7', rsiGrade7);
    if (j['type'] is String) type = j['type'] as String;
    if (j['sub'] is String) sub = j['sub'] as String;
  }

  /// نسخة بنفس الإعدادات (لإخفاء مؤقت بدون تغيير اختيار المستخدم).
  ChartLayers copyWith({
    bool? sigs,
    bool? elgo,
    bool? d,
    bool? tr,
    bool? tp,
    bool? an0,
    bool? aor,
    bool? am,
    bool? nova,
    bool? edgeCore,
    bool? cd,
    bool? epro,
    bool? fr,
    bool? we,
    bool? ss,
    bool? nx,
    bool? w,
    bool? hx,
    bool? isLine,
    bool? hh,
    bool? gf,
    bool? po,
    bool? poc,
    bool? lo,
    bool? quantum,
    bool? or,
    bool? orFlow,
    bool? alka,
    bool? all,
    bool? zero,
    bool? mp,
    bool? mp2,
    bool? prime,
    bool? sm,
    bool? km,
    bool? dm,
    bool? st,
    bool? star,
    bool? maestro,
    bool? wa,
    bool? t,
  }) => ChartLayers()
    ..fib = fib
    ..vp = vp
    ..poc = poc ?? this.poc
    ..zones = zones
    ..vwap = vwap
    ..levels = levels
    ..ce = ce
    ..sigs = sigs ?? this.sigs
    ..fc = fc
    ..pats = pats
    ..ema = ema
    ..hh = hh ?? this.hh
    ..gf = gf ?? this.gf
    ..po = po ?? this.po
    ..algo = algo
    ..elgo = elgo ?? this.elgo
    ..d = d ?? this.d
    ..tr = tr ?? this.tr
    ..tp = tp ?? this.tp
    ..an0 = an0 ?? this.an0
    ..aor = aor ?? this.aor
    ..am = am ?? this.am
    ..nova = nova ?? this.nova
    ..edgeCore = edgeCore ?? this.edgeCore
    ..cd = cd ?? this.cd
    ..epro = epro ?? this.epro
    ..fr = fr ?? this.fr
    ..we = we ?? this.we
    ..ss = ss ?? this.ss
    ..nx = nx ?? this.nx
    ..w = w ?? this.w
    ..hx = hx ?? this.hx
    ..isLine = isLine ?? this.isLine
    ..lo = lo ?? this.lo
    ..quantum = quantum ?? this.quantum
    ..or = or ?? this.or
    ..orFlow = orFlow ?? this.orFlow
    ..alka = alka ?? this.alka
    ..all = all ?? this.all
    ..zero = zero ?? this.zero
    ..mp = mp ?? this.mp
    ..mp2 = mp2 ?? this.mp2
    ..prime = prime ?? this.prime
    ..sm = sm ?? this.sm
    ..km = km ?? this.km
    ..dm = dm ?? this.dm
    ..st = st ?? this.st
    ..star = star ?? this.star
    ..vol = vol
    ..sr = sr
    ..lt = lt
    ..pq = pq
    ..king = king
    ..aiak = aiak
    ..q = q
    ..mtf = mtf
    ..fast = fast
    ..fz = fz
    ..vote = vote
    ..zz = zz
    ..za = za
    ..maestro = maestro ?? this.maestro
    ..wa = wa ?? this.wa
    ..t = t ?? this.t
    ..structureDots = structureDots
    ..rsiGrade7 = rsiGrade7
    ..tz = tz
    ..type = type
    ..sub = sub;
}

/// ألوان مؤشر 0.1: أزرق للصعود وأصفر للهبوط.
const zeroUp = Color(0xFF2E8BFF), zeroDown = Color(0xFFFFD60A);

/// خط الكتابة في الشارت (null = خط النظام). يُغيَّر في اختبارات لقطات الشاشة فقط.
String? chartFont = 'Cairo';

const _tfMin = {
  '1m': 1,
  '5m': 5,
  '15m': 15,
  '30m': 30,
  '1h': 60,
  '4h': 240,
  '1d': 1440,
};

/// خطوة "جميلة" للمحور (1 ، 2 ، 2.5 ، 5 × 10^n).
double _niceStep(double raw) {
  if (raw <= 0 || raw.isNaN) return 1;
  final e = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / e;
  final m = f <= 1
      ? 1.0
      : f <= 2
      ? 2.0
      : f <= 2.5
      ? 2.5
      : f <= 5
      ? 5.0
      : 10.0;
  return m * e;
}

/// Our own candlestick chart (no TradingView, no WebView).
/// Pinch = zoom, drag = scroll, long-press = crosshair, double-tap = reset.
class NativeChart extends StatefulWidget {
  final List<Candle> candles;
  final TradeSignal? signal;
  final Forecast? forecast;
  final AlgoResult? algo;
  final AlgoResult? elgo;
  final DResult? dResult;
  final GfResult? gfResult;
  final TRResult? trResult;
  final AN0Result? an0Result;
  final LOResult? loResult;
  final QuantumResult? quantumResult;
  final SmcResult? smcResult;
  final OrFlowResult? orFlowResult;
  final AlkaResult? alka;
  final AllResult? allR;
  final ZeroResult? zero;
  final AllResult? mpR;
  final AllResult? mp2R;
  final AllResult? primeR;
  final AllResult? smR;
  final AllResult? kmR;
  final AllResult? dmR;
  final StResult? stR;
  final StarResult? starR;
  final AllResult? ltR;
  final AllResult? pqR;
  final AllResult? akR;
  final QResult? qR;
  final KingResult? kingR;
  final AllResult? mtfR;
  final AllResult? fastR;
  final FzResult? fzR;
  final AllResult? voteR;
  final List<ChartMark>? zMarks; // علامات Z
  final ZResult? zRes; // مستويات Z الحالية (دخول/وقف/أهداف)
  final List<ChartMark>? zaMarks; // إشارات ZA المؤكدة عند إغلاق الشمعة
  final List<ChartMark>? rsiMarks; // إشارات RSI بدرجات A–E على لوحة RSI فقط
  final MarketSymbol sym;
  final String tf;
  final List<Candle>? higher;
  final List<Candle>? daily;
  final ChartLayers layers;
  final ValueChanged<int?>?
  onSelect; // رقم الشمعة تحت المؤشر المتقاطع (null عند الإخفاء)
  final Listenable? repaint; // يعيد الرسم فوراً مع كل سعر لحظي
  const NativeChart({
    super.key,
    required this.candles,
    required this.signal,
    this.forecast,
    this.algo,
    this.elgo,
    this.dResult,
    this.gfResult,
    this.trResult,
    this.an0Result,
    this.loResult,
    this.quantumResult,
    this.smcResult,
    this.orFlowResult,
    this.alka,
    this.allR,
    this.zero,
    this.mpR,
    this.mp2R,
    this.primeR,
    this.smR,
    this.kmR,
    this.dmR,
    this.stR,
    this.starR,
    this.ltR,
    this.pqR,
    this.akR,
    this.qR,
    this.kingR,
    this.mtfR,
    this.fastR,
    this.fzR,
    this.voteR,
    this.zMarks,
    this.zRes,
    this.zaMarks,
    this.rsiMarks,
    this.onSelect,
    this.repaint,
    required this.sym,
    required this.tf,
    this.higher,
    this.daily,
    required this.layers,
  });

  @override
  State<NativeChart> createState() => _NativeChartState();
}

/// حالة الحركة الناعمة بين الإطارات: مدى السعر يتحرك تدريجياً بدل القفز،
/// وإغلاق الشمعة الحية يتحرك بنعومة مع كل سعر جديد.
class _Smooth {
  String key = '';
  double hi = double.nan, lo = double.nan;
  int closeTs = 0;
  double close = double.nan;
  bool moving = false;
  VoidCallback? onMove;
}

class _NativeChartState extends State<NativeChart>
    with TickerProviderStateMixin {
  static const _homeShift = -6.0;
  double visible = 70, shift = _homeShift, _baseVisible = 70;
  double yZoom = 1, _baseYZoom = 1; // تكبير عمودي يدوي (اسحب على محور السعر)
  bool _axisDrag = false;
  double _chartW = 1;
  Offset? cross;
  late final Ticker _ticker;
  final _sm = _Smooth();
  late final Ticker _smTicker;
  final _smTick = ValueNotifier<int>(0);
  late final AnimationController _home;
  double _hs0 = 0, _hv0 = 70, _hy0 = 1, _hs1 = 0, _hv1 = 70, _hy1 = 1;
  double _vel = 0; // سرعة التمرير بعد رفع الإصبع (شموع/ثانية)
  Duration _lastTick = Duration.zero;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    visible = _baseVisible = _defVisible(widget.tf);
    shift = _home0;
    _ticker = createTicker(_onTick);
    // إطارات إضافية فقط أثناء الحركة الناعمة (مدى السعر أو الشمعة الحية)
    _smTicker = createTicker((_) {
      if (_sm.moving) {
        _smTick.value++;
      } else {
        _smTicker.stop();
      }
    });
    _sm.onMove = () {
      if (_smTicker.isActive) return;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_smTicker.isActive && _sm.moving) _smTicker.start();
      });
    };
    // رجوع ناعم لآخر سعر (نقرتان أو زر "آخر سعر")
    _home =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 380),
        )..addListener(() {
          final t = Curves.easeOutCubic.transform(_home.value);
          setState(() {
            shift = _hs0 + (_hs1 - _hs0) * t;
            visible = _hv0 + (_hv1 - _hv0) * t;
            yZoom = _hy0 + (_hy1 - _hy0) * t;
          });
        });
    // تحديث العدّاد التنازلي لإغلاق الشمعة كل ثانية
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && cross == null) setState(() {});
    });
  }

  /// عدد الشموع على الشاشة: أكثر في الفريمات الصغيرة حتى تظهر الإشارات
  static double _defVisible(String tf) => tf == '1m' || tf == '5m' ? 120 : 70;

  @override
  void didUpdateWidget(covariant NativeChart old) {
    super.didUpdateWidget(old);
    if (old.tf != widget.tf) {
      visible = _baseVisible = _defVisible(widget.tf);
      shift = _home0;
    } else if (old.layers.q != widget.layers.q && shift.abs() < 20) {
      shift = _home0;
    }
  }

  /// مع Q نترك مساحة أكبر يمين آخر شمعة لرسم الخريطة.
  double get _home0 => widget.layers.q ? -14.0 : _homeShift;

  void _goHome({bool resetZoom = false}) {
    _stopFling();
    _hs0 = shift;
    _hv0 = visible;
    _hy0 = yZoom;
    _hs1 = _home0;
    _hv1 = resetZoom ? _defVisible(widget.tf) : visible;
    _hy1 = resetZoom ? 1 : yZoom;
    _home.forward(from: 0);
  }

  @override
  void dispose() {
    _home.dispose();
    _smTicker.dispose();
    _smTick.dispose();
    _ticker.dispose();
    _clock?.cancel();
    super.dispose();
  }

  double get _maxShift => math.max(0, widget.candles.length - 20).toDouble();

  void _onTick(Duration t) {
    final dt = (t - _lastTick).inMicroseconds / 1e6;
    _lastTick = t;
    if (dt <= 0 || dt > 0.1) return;
    setState(() {
      shift = (shift + _vel * dt).clamp(-12.0, _maxShift).toDouble();
      _vel *= math.pow(0.04, dt).toDouble(); // احتكاك
    });
    if (_vel.abs() < 2 || shift <= -12 || shift >= _maxShift) {
      _ticker.stop();
    }
  }

  int? _lastSel;
  void _setCross(Offset? p) {
    cross = p;
    int? idx;
    if (p != null && widget.candles.isNotEmpty) {
      final n = widget.candles.length;
      final barW = _chartW / visible;
      final left = n - 1 - shift - visible + 1;
      idx = (p.dx.clamp(0.0, _chartW) / barW + left - 0.5)
          .round()
          .clamp(0, n - 1)
          .toInt();
    }
    if (idx != _lastSel) {
      _lastSel = idx;
      widget.onSelect?.call(idx);
    }
  }

  void _stopFling() {
    if (_ticker.isActive) _ticker.stop();
    _vel = 0;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _chartW = math.max(1.0, box.maxWidth - _Painter.axisW);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onScaleStart: (d) {
                  _stopFling();
                  _baseVisible = visible;
                  _baseYZoom = yZoom;
                  _axisDrag =
                      d.pointerCount == 1 && d.localFocalPoint.dx > _chartW;
                },
                onScaleUpdate: (d) {
                  final n = widget.candles.length;
                  setState(() {
                    if (_axisDrag) {
                      // سحب عمودي على محور السعر = تكبير/تصغير السعر
                      yZoom = (yZoom * math.exp(d.focalPointDelta.dy / 150))
                          .clamp(0.2, 6.0)
                          .toDouble();
                      return;
                    }
                    final barW0 = _chartW / visible;
                    if (d.pointerCount >= 2) {
                      // تكبير حول نقطة الإصبعين: الشمعة تحت الأصابع تبقى مكانها
                      final fx = d.localFocalPoint.dx.clamp(0.0, _chartW);
                      final right0 = n - 1 - shift;
                      final left0 = right0 - visible + 1;
                      final idxF = left0 + fx / barW0 - 0.5;
                      visible = (_baseVisible / d.horizontalScale)
                          .clamp(20.0, 320.0)
                          .toDouble();
                      final bw = _chartW / visible;
                      final left1 = idxF - fx / bw + 0.5;
                      shift = n - 1 - (left1 + visible - 1);
                      if (d.verticalScale > 0 &&
                          (d.verticalScale - 1).abs() > 0.15 &&
                          (d.horizontalScale - 1).abs() < 0.05) {
                        yZoom = (_baseYZoom / d.verticalScale)
                            .clamp(0.2, 6.0)
                            .toDouble();
                      }
                    }
                    final barW = _chartW / visible;
                    shift = (shift + d.focalPointDelta.dx / barW)
                        .clamp(-12.0, _maxShift)
                        .toDouble();
                  });
                },
                onScaleEnd: (d) {
                  if (_axisDrag || d.pointerCount > 0) return;
                  final barW = _chartW / visible;
                  _vel = d.velocity.pixelsPerSecond.dx / barW;
                  if (_vel.abs() > 8) {
                    _lastTick = Duration.zero;
                    _ticker.start();
                  }
                },
                onTapDown: (_) => _stopFling(),
                onTap: () {
                  if (cross != null) setState(() => _setCross(null));
                },
                onLongPressStart: (d) =>
                    setState(() => _setCross(d.localPosition)),
                onLongPressMoveUpdate: (d) =>
                    setState(() => _setCross(d.localPosition)),
                onDoubleTap: () {
                  setState(() => _setCross(null));
                  _goHome(resetZoom: true);
                },
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _Painter(
                    widget.candles,
                    widget.signal,
                    widget.forecast,
                    widget.sym,
                    widget.tf,
                    widget.higher,
                    widget.daily,
                    visible,
                    shift,
                    cross,
                    widget.layers,
                    yZoom,
                    DateTime.now().toUtc(),
                    widget.algo,
                    widget.repaint == null
                        ? _smTick
                        : Listenable.merge([widget.repaint, _smTick]),
                    widget.alka,
                    widget.allR,
                    widget.zero,
                    widget.mpR,
                    widget.mp2R,
                    widget.primeR,
                    widget.smR,
                    widget.kmR,
                    widget.dmR,
                    widget.stR,
                    widget.starR,
                    widget.ltR,
                    _sm,
                    widget.pqR,
                    widget.kingR,
                    widget.akR,
                    widget.qR,
                    widget.mtfR,
                    widget.fastR,
                    widget.fzR,
                    widget.voteR,
                    widget.zMarks,
                    widget.zRes,
                    widget.zaMarks,
                    widget.elgo,
                    widget.dResult,
                    widget.trResult,
                    widget.loResult,
                    widget.quantumResult,
                    widget.rsiMarks,
                    widget.smcResult,
                    widget.an0Result,
                    widget.gfResult,
                    widget.orFlowResult,
                  ),
                ),
              ),
            ),
            // زر الرجوع لآخر سعر عند التمرير للخلف
            if (shift > 4)
              Positioned(
                right: _Painter.axisW + 8,
                bottom: _Painter.timeH + 8,
                child: Material(
                  color: AppColors.card.withOpacity(0.94),
                  shape: StadiumBorder(
                    side: BorderSide(color: AppColors.gold.withOpacity(0.55)),
                  ),
                  elevation: 2,
                  shadowColor: Colors.black54,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _goHome(),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'آخر سعر',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_double_arrow_right,
                            size: 16,
                            color: AppColors.gold,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // أزرار تحكم سريعة بالتكبير/التصغير وإعادة الضبط
            if (cross == null)
              Positioned(
                left: 6,
                bottom: _Painter.timeH + 8,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.card.withOpacity(0.86),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.border.withOpacity(0.9),
                      width: 0.8,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black38, blurRadius: 6),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => setState(() {
                          _stopFling();
                          visible = (visible * 0.82).clamp(20.0, 320.0).toDouble();
                        }),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.add_rounded,
                            size: 15,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => setState(() {
                          _stopFling();
                          visible = (visible * 1.22).clamp(20.0, 320.0).toDouble();
                        }),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.remove_rounded,
                            size: 15,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                      if ((yZoom - 1.0).abs() > 0.05 ||
                          (visible - _defVisible(widget.tf)).abs() > 4 ||
                          shift.abs() > 4)
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => _goHome(resetZoom: true),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(
                              Icons.center_focus_strong_rounded,
                              size: 14,
                              color: AppColors.gold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            // الضغط مطولاً يُبقي المؤشر ظاهراً؛ زر لإخفائه
            if (cross != null)
              Positioned(
                left: 6,
                bottom: _Painter.timeH + 8,
                child: Material(
                  color: AppColors.card.withOpacity(0.92),
                  shape: const CircleBorder(
                    side: BorderSide(color: AppColors.border),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _setCross(null)),
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  static const axisW = 62.0, timeH = 20.0;
  final List<Candle> c;
  final TradeSignal? s;
  final Forecast? f;
  final MarketSymbol sym;
  final String tf;
  final List<Candle>? higher;
  final List<Candle>? daily;
  final double visible, shift;
  final Offset? cross;
  final ChartLayers L;
  final double yZoom;
  final DateTime now;
  final AlgoResult? al;
  final AlgoResult? eg;
  final AlkaResult? ak;
  final AllResult? ar;
  final ZeroResult? zr;
  final AllResult? mr;
  final AllResult? mp2r;
  final AllResult? primer;
  final AllResult? smr;
  final AllResult? kmr;
  final AllResult? dmr;
  final StResult? str;
  final StarResult? starr;
  final AllResult? ltr;
  final _Smooth? sm;
  final AllResult? pqr;
  final AllResult? akr;
  final QResult? qr;
  final KingResult? kingr;
  final AllResult? mtfr;
  final AllResult? fastr;
  final FzResult? fzr;
  final AllResult? voter;
  final List<ChartMark>? zm;
  final ZResult? zres;
  final List<ChartMark>? zam;
  final List<ChartMark>? rsim;
  final DResult? dr;
  final GfResult? gf;
  final TRResult? tr;
  final LOResult? lor;
  final QuantumResult? quantum;
  final SmcResult? smc;
  final OrFlowResult? orFlow;
  final AN0Result? an0;
  _Painter(
    this.c,
    this.s,
    this.f,
    this.sym,
    this.tf,
    this.higher,
    this.daily,
    this.visible,
    this.shift,
    this.cross,
    this.L,
    this.yZoom,
    this.now,
    this.al,
    Listenable? repaint, [
    this.ak,
    this.ar,
    this.zr,
    this.mr,
    this.mp2r,
    this.primer,
    this.smr,
    this.kmr,
    this.dmr,
    this.str,
    this.starr,
    this.ltr,
    this.sm,
    this.pqr,
    this.kingr,
    this.akr,
    this.qr,
    this.mtfr,
    this.fastr,
    this.fzr,
    this.voter,
    this.zm,
    this.zres,
    this.zam,
    this.eg,
    this.dr,
    this.tr,
    this.lor,
    this.quantum,
    this.rsim,
    this.smc,
    this.an0,
    this.gf,
    this.orFlow,
  ]) : super(repaint: repaint);

  // يبقى التلوين ثابتاً لحظة فتح شمعة جديدة قبل وصول التحليل التالي
  bool get _algoOn =>
      L.algo &&
      al != null &&
      al!.trend.length <= c.length &&
      al!.trend.length >= c.length - 3;

  bool get _elgoOn =>
      L.elgo &&
      eg != null &&
      eg!.trend.length <= c.length &&
      eg!.trend.length >= c.length - 3;

  // ألوان AAB Algo حسب الاتجاه وقوته
  static const _algoUp = [
    Color(0xFF2E7D6B),
    Color(0xFF16C784),
    Color(0xFF00E676),
  ];
  static const _algoDn = [
    Color(0xFF8E3B46),
    Color(0xFFEA3943),
    Color(0xFFFF1744),
  ];

  static const _up = AppColors.tvUp, _down = AppColors.tvDown;

  /// علامات النجوم: «ضغط» و«قاع أعلى»/«قمة أدنى» و«+» للإشارة الإضافية
  String _starTag(StarResult r, int i, int d, bool extra) => [
    if (r.isHot(i, d)) 'ضغط',
    if (r.isHeld(i, d)) d > 0 ? 'قاع أعلى' : 'قمة أدنى',
    if (r.isNear(i, d)) 'ممتاز',
    if (extra) '+',
  ].join(' ');

  void _txt(
    Canvas cv,
    String t,
    Offset o, {
    Color color = AppColors.muted,
    double size = 10,
    Color? bg,
    bool bold = false,
    bool rtl = false,
    bool endAt = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontFamily: chartFont,
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    )..layout();
    if (endAt) o = Offset(o.dx - tp.width, o.dy); // o = نهاية النص (يمينه)
    if (bg != null) {
      cv.drawRect(
        Rect.fromLTWH(o.dx - 2, o.dy - 1, tp.width + 4, tp.height + 2),
        Paint()..color = bg,
      );
    }
    tp.paint(cv, o);
  }

  void _dashed(
    Canvas cv,
    double x1,
    double x2,
    double y,
    Paint p, {
    double dash = 5,
    double gap = 4,
  }) {
    var x = x1;
    while (x < x2) {
      cv.drawLine(Offset(x, y), Offset(math.min(x + dash, x2), y), p);
      x += dash + gap;
    }
  }

  void _loBalloon(
    Canvas cv,
    String label,
    Offset anchor,
    Color color, {
    required bool above,
    required double maxW,
    required double maxH,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: chartFont,
          color: Colors.white,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const px = 7.0, py = 3.5, pointer = 5.0;
    final width = tp.width + px * 2;
    final height = tp.height + py * 2;
    final left = (anchor.dx - width / 2)
        .clamp(1.0, math.max(1.0, maxW - width - 1))
        .toDouble();
    final top = (above ? anchor.dy - height - pointer : anchor.dy + pointer)
        .clamp(1.0, math.max(1.0, maxH - height - pointer - 1))
        .toDouble();
    final rect = Rect.fromLTWH(left, top, width, height);
    cv.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      Paint()..color = color,
    );
    final cx = anchor.dx.clamp(left + 8, left + width - 8).toDouble();
    final tail = Path();
    if (above) {
      tail
        ..moveTo(cx - 4, rect.bottom - 1)
        ..lineTo(anchor.dx, math.min(maxH - 1, rect.bottom + pointer))
        ..lineTo(cx + 4, rect.bottom - 1)
        ..close();
    } else {
      tail
        ..moveTo(cx - 4, rect.top + 1)
        ..lineTo(anchor.dx, math.max(1, rect.top - pointer))
        ..lineTo(cx + 4, rect.top + 1)
        ..close();
    }
    cv.drawPath(tail, Paint()..color = color);
    tp.paint(cv, Offset(left + px, top + py));
  }

  int _idxOf(int ts) {
    var lo = 0, hi = c.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (c[mid].ts < ts) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  double _zaVwmaAt(int i, {int? period}) {
    final window = period ?? zaProfileForTimeframe(tf).vwmaPeriod;
    final from = math.max(0, i - window + 1).toInt();
    var weighted = 0.0, volume = 0.0, simple = 0.0;
    var count = 0;
    for (var j = from; j <= i; j++) {
      final q = c[j];
      final price = (q.open + q.high + q.low + q.close) / 4;
      if (!price.isFinite) continue;
      simple += price;
      count++;
      if (q.volume.isFinite && q.volume > 0) {
        weighted += price * q.volume;
        volume += q.volume;
      }
    }
    if (volume > 0) return weighted / volume;
    return count > 0 ? simple / count : double.nan;
  }

  double _zaAtrAt(int i, {int? period}) {
    if (i < 1) return double.nan;
    final window = period ?? zaProfileForTimeframe(tf).atrPeriod;
    final from = math.max(1, i - window + 1).toInt();
    var total = 0.0, count = 0;
    for (var j = from; j <= i; j++) {
      final q = c[j], prev = c[j - 1];
      final tr = math.max(
        q.high - q.low,
        math.max((q.high - prev.close).abs(), (q.low - prev.close).abs()),
      );
      if (!tr.isFinite) continue;
      total += tr;
      count++;
    }
    return count > 0 ? total / count : double.nan;
  }

  int _zaTrendAt(int i) {
    final slopeBars = zaProfileForTimeframe(tf).trendSlopeBars;
    if (i < slopeBars) return 0;
    final mid = _zaVwmaAt(i), prev = _zaVwmaAt(i - slopeBars);
    if (!mid.isFinite || !prev.isFinite) return 0;
    if (c[i].close > mid && mid > prev) return 1;
    if (c[i].close < mid && mid < prev) return -1;
    return 0;
  }

  String _time(DateTime t) {
    if (tf == '1d')
      return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  /// لافتات على محور السعر (دخول/وقف/هدف) تُرسم في النهاية بدون تداخل.
  final _axis = <(double, String, String, Color)>[];

  @override
  void paint(Canvas canvas, Size size) {
    _axis.clear();
    sm?.moving = false;
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.tvBg);
    final n = c.length;
    if (n < 2) {
      _txt(
        canvas,
        'جاري تحميل البيانات…',
        Offset(size.width / 2 - 55, size.height / 2),
        size: 12,
      );
      return;
    }
    final fullH = size.height - timeH;
    final subH = L.sub == 'none' ? 0.0 : math.max(50.0, fullH * 0.16);
    final w = size.width - axisW, h = fullH - subH;
    final rightIdx = n - 1 - shift;
    final leftIdx = rightIdx - visible + 1;
    final barW = w / visible;
    double xOf(double i) => (i - leftIdx + 0.5) * barW;
    final i0 = math.max(0, leftIdx.floor()),
        i1 = math.min(n - 1, rightIdx.ceil());
    if (i0 > i1) return;
    final aorSignalsOnChart = L.aor ? aorSignals(c) : const <AorSignal>[];
    final amSignalsOnChart = L.am ? amSignals(c) : const <AmSignal>[];
    final tpDuration = tpDurationForTimeframe(tf);
    final tpResult = L.tp && tpDuration != null
        ? buildTp(c, candleDuration: tpDuration)
        : null;
    final eproResult = (L.epro || L.fr) ? buildEpro(c) : null;
    final frResult = L.fr ? buildFr(c) : null;
    final weResult = L.we ? buildWe(c) : null;
    final ssResult = L.ss ? buildSs(c) : null;
    final nxResult = L.nx ? buildNx(c) : null;
    final wResult = L.w ? buildW(c) : null;
    final hxResult = L.hx ? buildHx(c) : null;
    final isResult = L.isLine ? buildIs(c) : null;
    GfSignal? latestVisibleGf;
    if (L.gf && gf != null) {
      for (final signal in gf!.signals) {
        if (signal.i <= i1 && signal.entryIndex >= i0) latestVisibleGf = signal;
      }
    }
    AN0Signal? latestVisibleAn0;
    if (L.an0 && an0 != null) {
      for (final signal in an0!.signals) {
        if (signal.index >= i0 && signal.index <= i1) latestVisibleAn0 = signal;
      }
    }
    final poResult = L.po ? buildMovingPoc(c) : null;
    final novaChannelOnChart = L.nova
        ? novaChannel(c)
        : const <NovaChannelPoint>[];
    final novaSignalsOnChart = L.nova ? novaSignals(c) : const <NovaSignal>[];
    final waSignalsOnChart = L.wa ? computeKae(c).signals : const <KaeSignal>[];
    final tSignalsOnChart = L.t ? buildT(c).signals : const <TSignal>[];
    final edgeSignalsOnChart = L.edgeCore
        ? edgeCoreSignals(c, higher: higher)
        : const <EdgeCoreSignal>[];
    final cdSnapshot = L.cd ? buildCd(c, timeframe: tf, daily: daily) : null;
    NovaSignal? latestVisibleNova;
    for (final signal in novaSignalsOnChart) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleNova = signal;
    }
    KaeSignal? latestVisibleWa;
    for (final signal in waSignalsOnChart) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleWa = signal;
    }
    TSignal? latestVisibleT;
    for (final signal in tSignalsOnChart) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleT = signal;
    }
    EdgeCoreSignal? latestVisibleEdge;
    for (final signal in edgeSignalsOnChart) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleEdge = signal;
    }
    CdSignal? latestVisibleCd;
    for (final signal in cdSnapshot?.signals ?? const <CdSignal>[]) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleCd = signal;
    }
    AmSignal? latestVisibleAm;
    for (final signal in amSignalsOnChart) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleAm = signal;
    }
    AorSignal? latestVisibleAor;
    for (final signal in aorSignalsOnChart) {
      if (signal.index >= i0 && signal.index <= i1) latestVisibleAor = signal;
    }
    TpTrade? latestVisibleTp;
    for (final trade in tpResult?.trades ?? const <TpTrade>[]) {
      final signalVisible = trade.signalI >= i0 && trade.signalI <= i1;
      final tradeVisible =
          trade.entryI <= i1 && (trade.exitI < 0 || trade.exitI >= i0);
      if (signalVisible || tradeVisible) latestVisibleTp = trade;
    }
    final zaProfile = zaProfileForTimeframe(tf);
    final zaClose = L.za ? [for (final candle in c) candle.close] : <double>[];
    final zaEma20 = L.za
        ? ema(zaClose, zaProfile.triggerEmaPeriod)
        : <double>[];
    final zaEma50 = L.za
        ? ema(zaClose, zaProfile.directionEmaPeriod)
        : <double>[];

    // الشموع المعروضة: عادية أو Heikin Ashi
    final k = L.type == 'ha' ? _heikin() : c;

    double hi = -double.infinity, lo = double.infinity;
    for (var i = i0; i <= i1; i++) {
      hi = math.max(hi, k[i].high);
      lo = math.min(lo, k[i].low);
    }
    if (L.orFlow && orFlow != null) {
      for (var i = i0; i <= i1 && i < orFlow!.points.length; i++) {
        final point = orFlow!.points[i];
        if (!point.upper.isFinite || !point.lower.isFinite) continue;
        hi = math.max(hi, point.upper);
        lo = math.min(lo, point.lower);
      }
    }
    if (latestVisibleAor != null) {
      hi = math.max(
        hi,
        math.max(
          latestVisibleAor.zoneTop,
          math.max(
            latestVisibleAor.entry,
            math.max(latestVisibleAor.stopLoss, latestVisibleAor.takeProfit),
          ),
        ),
      );
      lo = math.min(
        lo,
        math.min(
          latestVisibleAor.zoneBottom,
          math.min(
            latestVisibleAor.entry,
            math.min(latestVisibleAor.stopLoss, latestVisibleAor.takeProfit),
          ),
        ),
      );
    }
    if (latestVisibleTp != null) {
      final trade = latestVisibleTp!;
      for (final price in [
        trade.zoneTop,
        trade.zoneBottom,
        trade.entry,
        trade.stop,
        trade.target4R,
        trade.bosLevel,
      ]) {
        hi = math.max(hi, price);
        lo = math.min(lo, price);
      }
    }
    if (latestVisibleAn0 != null) {
      final signal = latestVisibleAn0!;
      hi = math.max(
        hi,
        math.max(signal.entry, math.max(signal.target, signal.fvgTop)),
      );
      lo = math.min(
        lo,
        math.min(signal.invalidation, math.min(signal.fvgBottom, signal.entry)),
      );
    }
    if (latestVisibleGf != null) {
      final trade = latestVisibleGf!;
      for (final price in [
        trade.entry,
        trade.stop,
        trade.target1,
        trade.target2,
        trade.target3,
      ]) {
        hi = math.max(hi, price);
        lo = math.min(lo, price);
      }
    }
    if (latestVisibleNova != null) {
      final List<double> levels = [
        latestVisibleNova!.entry,
        latestVisibleNova!.stopLoss,
        latestVisibleNova!.tp1,
        latestVisibleNova!.tp2,
        latestVisibleNova!.tp3,
      ];
      for (final double price in levels) {
        hi = math.max(hi, price);
        lo = math.min(lo, price);
      }
    }
    if (latestVisibleEdge != null) {
      for (final double price in <double>[
        latestVisibleEdge!.entry,
        latestVisibleEdge!.stopLoss,
        latestVisibleEdge!.tp3,
      ]) {
        hi = math.max(hi, price);
        lo = math.min(lo, price);
      }
    }
    if (latestVisibleCd != null) {
      for (final double price in <double>[
        latestVisibleCd!.entry,
        latestVisibleCd!.stopLoss,
        latestVisibleCd!.tp3,
      ]) {
        hi = math.max(hi, price);
        lo = math.min(lo, price);
      }
    }
    if (latestVisibleT != null) {
      for (final double price in <double>[
        latestVisibleT!.entry,
        latestVisibleT!.stopLoss,
        latestVisibleT!.tp2,
      ]) {
        hi = math.max(hi, price);
        lo = math.min(lo, price);
      }
    }
    if (cdSnapshot != null) {
      for (var i = i0; i <= i1 && i < cdSnapshot.flowLine.length; i++) {
        final price = cdSnapshot.flowLine[i];
        if (price.isFinite) {
          hi = math.max(hi, price);
          lo = math.min(lo, price);
        }
      }
    }
    if (L.lo && lor != null) {
      LiquidityTrade? visibleTrade;
      for (final trade in lor!.trades) {
        final tradeEnd = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        if (trade.i <= i1 && tradeEnd >= i0) visibleTrade = trade;
      }
      if (visibleTrade != null) {
        hi = math.max(hi, visibleTrade.tp3);
        lo = math.min(lo, visibleTrade.tp3);
      }
    }
    if (poResult != null) {
      for (var i = i0; i <= i1; i++) {
        final value = poResult.poc[i];
        if (value.isFinite) {
          hi = math.max(hi, value);
          lo = math.min(lo, value);
        }
      }
    }
    if (!(hi > lo)) hi = lo + 1;
    final hasVol = L.vol && c.sublist(i0, i1 + 1).any((e) => e.volume > 0);
    final pad = (hi - lo) * 0.08;
    hi += pad;
    lo -= pad * (hasVol ? 2.5 : 1); // مساحة لأعمدة الحجم
    if (yZoom != 1) {
      final mid = (hi + lo) / 2, half = (hi - lo) / 2 * yZoom;
      hi = mid + half;
      lo = mid - half;
    }
    // حركة ناعمة لمدى السعر: يتجه للهدف تدريجياً بدل القفز أثناء التمرير والتكبير
    final smo = sm;
    if (smo != null) {
      final key = '${sym.code}|$tf|${L.type}|${L.sub}|${L.vol}';
      if (smo.key != key || smo.hi.isNaN || cross != null) {
        smo
          ..key = key
          ..hi = hi
          ..lo = lo;
      } else {
        final eps = (hi - lo) * 0.0015;
        final dh = hi - smo.hi, dl = lo - smo.lo;
        if (dh.abs() > eps || dl.abs() > eps) {
          smo.hi += dh * 0.32;
          smo.lo += dl * 0.32;
          smo.moving = true;
          smo.onMove?.call();
        } else {
          smo.hi = hi;
          smo.lo = lo;
        }
        hi = smo.hi;
        lo = smo.lo;
      }
    }
    double yOf(double p) => h * (hi - p) / (hi - lo);
    bool inY(double p) => p <= hi && p >= lo;

    // خلفية بتدرج خفيف جداً
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, fullH),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF161B29), AppColors.tvBg],
        ).createShader(Rect.fromLTWH(0, 0, w, fullH)),
    );
    // ── منطقة الاتجاه (هيكل السوق): صندوق بين آخر قمة وآخر قاع، لونه أخضر (صاعد) / أحمر (هابط) / رمادي (متذبذب)
    if (L.tz) {
      final td = trendZoneCached(c);
      final z = td.zone;
      Color colOf(int v) => v > 0
          ? const Color(0xFF00C853)
          : v < 0
          ? const Color(0xFFFF8A3D)
          : const Color(0xFF9E9EAE);
      final chs = futureChannels(c);
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      for (final ch in chs) {
        final cur = identical(ch, chs.last);
        final a0 = ch.from, b0 = cur ? n - 1 + 20 : ch.to;
        if (b0 < i0 || a0 > i1 + 20) continue;
        final col = colOf(ch.dir);
        final xa = xOf(a0.toDouble()) - barW / 2,
            xb = xOf(b0.toDouble()) + barW / 2;
        double ya(double off) => yOf(ch.mid(a0.toDouble()) + off);
        double yb(double off) => yOf(ch.mid(b0.toDouble()) + off);
        final path = Path()
          ..moveTo(xa, ya(ch.w))
          ..lineTo(xb, yb(ch.w))
          ..lineTo(xb, yb(-ch.w))
          ..lineTo(xa, ya(-ch.w))
          ..close();
        canvas.drawPath(
          path,
          Paint()..color = col.withOpacity(cur ? 0.14 : 0.08),
        );
        final ln = Paint()
          ..color = col.withOpacity(cur ? 0.9 : 0.55)
          ..strokeWidth = 1.1;
        canvas.drawLine(Offset(xa, ya(ch.w)), Offset(xb, yb(ch.w)), ln);
        canvas.drawLine(Offset(xa, ya(-ch.w)), Offset(xb, yb(-ch.w)), ln);
        canvas.drawLine(
          Offset(xa, ya(0)),
          Offset(xb, yb(0)),
          Paint()
            ..color = col.withOpacity(0.5)
            ..strokeWidth = 0.9,
        );
        // ◆ عند بداية الترند
        final px0 = xOf(a0.toDouble()),
            py0 =
                yOf(ch.dir > 0 ? c[a0].low : c[a0].high) +
                (ch.dir > 0 ? 9 : -9);
        final dm = Path()
          ..moveTo(px0, py0 - 5)
          ..lineTo(px0 + 5, py0)
          ..lineTo(px0, py0 + 5)
          ..lineTo(px0 - 5, py0)
          ..close();
        canvas.drawPath(dm, Paint()..color = col);
        if (cur) {
          final fp = ch.mid(b0.toDouble());
          final t = TextPainter(
            text: TextSpan(
              text: 'السعر المتوقع ${fp.toStringAsFixed(fp > 100 ? 2 : 5)}',
              style: TextStyle(
                fontFamily: chartFont,
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.rtl,
          )..layout();
          final ty = (yb(0) - t.height / 2)
              .clamp(2.0, h - t.height - 4)
              .toDouble();
          final r = Rect.fromLTWH(
            w - t.width - 14,
            ty - 2,
            t.width + 10,
            t.height + 4,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(5)),
            Paint()..color = const Color(0xFF2A2F3A),
          );
          t.paint(canvas, Offset(r.left + 5, r.top + 2));
        }
      }
      canvas.restore();
      final now = chs.isEmpty ? z[n - 1] : chs.last.dir;
      final txt = now > 0
          ? 'السوق صاعد'
          : now < 0
          ? 'السوق هابط'
          : 'السوق متذبذب';
      final col = colOf(now);
      final tpn = TextPainter(
        text: TextSpan(
          text: txt,
          style: TextStyle(
            fontFamily: chartFont,
            color: col,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      final r = Rect.fromLTWH(
        w - tpn.width - 22,
        26,
        tpn.width + 16,
        tpn.height + 6,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(7)),
        Paint()..color = AppColors.bg.withOpacity(0.85),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(7)),
        Paint()
          ..color = col.withOpacity(0.8)
          ..style = PaintingStyle.stroke,
      );
      tpn.paint(canvas, Offset(r.left + 8, r.top + 3));
    }
    // ── NOVA FLOW: حقل نبضي متدفق مستقل بصرياً عن AOR وAM.
    // الحسابات تأتي من novaChannel كما هي؛ هذا القسم يغيّر طريقة العرض فقط.
    if (L.nova && novaChannelOnChart.isNotEmpty) {
      final upper = Path();
      final lower = Path();
      final center = Path();
      var started = false;
      var lastPoint = -1;
      for (var i = i0; i <= i1 && i < novaChannelOnChart.length; i++) {
        final p = novaChannelOnChart[i];
        if (!p.upper.isFinite || !p.lower.isFinite || !p.center.isFinite)
          continue;
        final x = xOf(i.toDouble());
        if (!started) {
          upper.moveTo(x, yOf(p.upper));
          lower.moveTo(x, yOf(p.lower));
          center.moveTo(x, yOf(p.center));
          started = true;
        } else {
          upper.lineTo(x, yOf(p.upper));
          lower.lineTo(x, yOf(p.lower));
          center.lineTo(x, yOf(p.center));
        }
        lastPoint = i;
      }
      if (started && lastPoint >= i0) {
        final last = novaChannelOnChart[lastPoint];
        final flowColor = last.direction > 0
            ? const Color(0xFF22D3EE)
            : last.direction < 0
            ? const Color(0xFFF472B6)
            : const Color(0xFFA78BFA);
        final fill = Path()..addPath(upper, Offset.zero);
        final lowerPoints = <Offset>[];
        for (var i = lastPoint; i >= i0; i--) {
          final p = novaChannelOnChart[i];
          if (p.lower.isFinite)
            lowerPoints.add(Offset(xOf(i.toDouble()), yOf(p.lower)));
        }
        for (final point in lowerPoints) {
          fill.lineTo(point.dx, point.dy);
        }
        fill.close();
        // حقل نبضي: لا توجد حافتان متوازيتان؛ الاتساع يظهر كهالات حول النبض.
        canvas.drawPath(
          fill,
          Paint()..color = flowColor.withValues(alpha: 0.055),
        );
        var previous = -1;
        for (var i = i0; i <= lastPoint; i++) {
          final p = novaChannelOnChart[i];
          if (!p.center.isFinite || !p.upper.isFinite || !p.lower.isFinite)
            continue;
          if (previous >= 0) {
            final q = novaChannelOnChart[previous];
            final a = Offset(xOf(previous.toDouble()), yOf(q.center));
            final b = Offset(xOf(i.toDouble()), yOf(p.center));
            final core = p.pressure >= 0
                ? const Color(0xFF67E8F9)
                : const Color(0xFFF9A8D4);
            final strength = p.pressure.abs();
            canvas.drawLine(
              a,
              b,
              Paint()
                ..color = core.withValues(alpha: 0.12)
                ..strokeWidth = 10 + strength * 10,
            );
            canvas.drawLine(
              a,
              b,
              Paint()
                ..color = core.withValues(alpha: 0.72)
                ..strokeWidth = 1.6 + strength * 2.2,
            );
          }
          // نبضات عمودية: طولها يعكس اتساع الحقل، ولا تغيّر الإشارات.
          if ((i - i0) % 4 == 0) {
            final x = xOf(i.toDouble());
            final y = yOf(p.center);
            final radius = 2.0 + p.pressure.abs() * 3.0;
            canvas.drawLine(
              Offset(x, yOf(p.upper)),
              Offset(x, yOf(p.lower)),
              Paint()
                ..color = flowColor.withValues(
                  alpha: 0.12 + p.pressure.abs() * 0.18,
                )
                ..strokeWidth = 1.0,
            );
            canvas.drawCircle(
              Offset(x, y),
              radius,
              Paint()..color = flowColor.withValues(alpha: 0.9),
            );
          }
          previous = i;
        }
        canvas.drawPath(
          center,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.92)
            ..strokeWidth = 1.1
            ..style = PaintingStyle.stroke,
        );
        final status = last.direction > 0
            ? 'NOVA FLOW  ✦  نبض صاعد'
            : last.direction < 0
            ? 'NOVA FLOW  ✦  نبض هابط'
            : 'NOVA FLOW  •  نبض متوازن';
        _txt(
          canvas,
          status,
          Offset(8, 8),
          color: flowColor,
          size: 9.5,
          bold: true,
          bg: AppColors.bg.withValues(alpha: 0.88),
          rtl: true,
        );
      }
    }

    // إشارات NOVA الواضحة: العلامة هنا عرض فقط، والمنطق مصدره novaSignals دون تعديل.
    if (L.nova) {
      for (final signal in novaSignalsOnChart) {
        if (signal.index < i0 || signal.index > i1) continue;
        final buy = signal.direction > 0;
        final x = xOf(signal.index.toDouble());
        final y = yOf(buy ? c[signal.index].low : c[signal.index].high);
        final color = buy ? const Color(0xFF22D3EE) : const Color(0xFFF472B6);
        final marker = Path();
        if (buy) {
          marker
            ..moveTo(x, y + 15)
            ..lineTo(x - 7, y + 25)
            ..lineTo(x + 7, y + 25)
            ..close();
        } else {
          marker
            ..moveTo(x, y - 15)
            ..lineTo(x - 7, y - 25)
            ..lineTo(x + 7, y - 25)
            ..close();
        }
        canvas.drawPath(marker, Paint()..color = color.withValues(alpha: 0.95));
        _txt(
          canvas,
          buy ? 'NOVA BUY' : 'NOVA SELL',
          Offset(math.max(2.0, x - 31), buy ? y + 27 : y - 39),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.94),
        );
      }
    }

    if (L.nova && latestVisibleNova != null) {
      final signal = latestVisibleNova!;
      final startX = math.max(0.0, xOf(signal.index.toDouble()));
      void novaTarget(
        double price,
        String label,
        Color color, {
        double width = 1.1,
      }) {
        if (!inY(price)) return;
        final y = yOf(price);
        final pen = Paint()
          ..color = color.withValues(alpha: 0.92)
          ..strokeWidth = width;
        _dashed(canvas, startX, w, y, pen, dash: 5, gap: 3);
        _txt(
          canvas,
          'NOVA $label',
          Offset(math.max(2.0, w - 92), y - 13),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.92),
          rtl: false,
        );
        _axis.add((y, sym.fmt(price), 'NOVA $label', color));
      }

      novaTarget(signal.entry, 'ENTRY', const Color(0xFFE8F1FF), width: 1.5);
      novaTarget(signal.stopLoss, 'SL', _down);
      novaTarget(signal.tp1, 'TP1 1R', const Color(0xFF7DD3FC));
      novaTarget(signal.tp2, 'TP2 1.5R', const Color(0xFF38BDF8));
      novaTarget(signal.tp3, 'TP3 2R', const Color(0xFF35E0C0), width: 1.4);
    }

    // إشارات WA (KAE): الامتصاص والتمدد الحركي مع مستويات الدخول والوقف والأهداف.
    if (L.wa) {
      for (final signal in waSignalsOnChart) {
        if (signal.index < i0 || signal.index > i1) continue;
        final buy = signal.isBuy;
        final x = xOf(signal.index.toDouble());
        final y = yOf(buy ? c[signal.index].low : c[signal.index].high);
        final color = buy ? const Color(0xFF10B981) : const Color(0xFFF43F5E);
        final marker = Path();
        if (buy) {
          marker
            ..moveTo(x, y + 15)
            ..lineTo(x - 7, y + 25)
            ..lineTo(x + 7, y + 25)
            ..close();
        } else {
          marker
            ..moveTo(x, y - 15)
            ..lineTo(x - 7, y - 25)
            ..lineTo(x + 7, y - 25)
            ..close();
        }
        canvas.drawPath(marker, Paint()..color = color.withValues(alpha: 0.95));
        _txt(
          canvas,
          buy ? 'WA BUY' : 'WA SELL',
          Offset(math.max(2.0, x - 28), buy ? y + 27 : y - 39),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.94),
        );
      }
    }

    if (L.wa && latestVisibleWa != null) {
      final signal = latestVisibleWa!;
      final startX = math.max(0.0, xOf(signal.index.toDouble()));
      void waTarget(
        double price,
        String label,
        Color color, {
        double width = 1.1,
      }) {
        if (!inY(price)) return;
        final y = yOf(price);
        final pen = Paint()
          ..color = color.withValues(alpha: 0.92)
          ..strokeWidth = width;
        _dashed(canvas, startX, w, y, pen, dash: 5, gap: 3);
        _txt(
          canvas,
          'WA $label',
          Offset(math.max(2.0, w - 88), y - 13),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.92),
          rtl: false,
        );
        _axis.add((y, sym.fmt(price), 'WA $label', color));
      }

      waTarget(signal.entry, 'ENTRY', const Color(0xFFE8F1FF), width: 1.5);
      waTarget(signal.stopLoss, 'SL', _down);
      waTarget(signal.tp1, 'TP1 1.2R', const Color(0xFF38BDF8));
      waTarget(signal.tp2, 'TP2 2.0R', const Color(0xFF22C55E), width: 1.4);
    }

    // إشارات T: سحب السيولة الناضجة والارتداد مع مستويات الدخول والوقف وTP1 (1.0R) وTP2 (2.0R).
    if (L.t) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      for (final signal in tSignalsOnChart) {
        if (signal.index < i0 || signal.index > i1) continue;
        final buy = signal.isBuy;
        final x = xOf(signal.index.toDouble());
        final poolStartX = math.max(
          0.0,
          xOf(math.max(i0, signal.poolStartIndex).toDouble()),
        );
        final poolColor = buy
            ? const Color(0xFF38BDF8)
            : const Color(0xFFFB923C);
        if (inY(signal.sweptPoolPrice)) {
          final py = yOf(signal.sweptPoolPrice);
          canvas.drawLine(
            Offset(poolStartX, py),
            Offset(x, py),
            Paint()
              ..color = poolColor.withValues(alpha: 0.82)
              ..strokeWidth = 1.6,
          );
          canvas.drawCircle(
            Offset(x, py),
            3.2,
            Paint()..color = poolColor,
          );
        }

        final y = yOf(buy ? c[signal.index].low : c[signal.index].high);
        final color = buy ? const Color(0xFF00E676) : const Color(0xFFFF5252);
        final marker = Path();
        if (buy) {
          marker
            ..moveTo(x, y + 14)
            ..lineTo(x - 6.5, y + 24)
            ..lineTo(x + 6.5, y + 24)
            ..close();
        } else {
          marker
            ..moveTo(x, y - 14)
            ..lineTo(x - 6.5, y - 24)
            ..lineTo(x + 6.5, y - 24)
            ..close();
        }
        canvas.drawPath(marker, Paint()..color = color.withValues(alpha: 0.96));
        _txt(
          canvas,
          buy ? 'T BUY' : 'T SELL',
          Offset(math.max(2.0, x - 24), buy ? y + 26 : y - 38),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.94),
        );
      }
      canvas.restore();
    }

    if (L.t && latestVisibleT != null) {
      final signal = latestVisibleT!;
      final startX = math.max(0.0, xOf(signal.index.toDouble()));
      void tTarget(
        double price,
        String label,
        Color color, {
        double width = 1.1,
      }) {
        if (!inY(price)) return;
        final y = yOf(price);
        final pen = Paint()
          ..color = color.withValues(alpha: 0.92)
          ..strokeWidth = width;
        _dashed(canvas, startX, w, y, pen, dash: 5, gap: 3);
        _txt(
          canvas,
          'T $label',
          Offset(math.max(2.0, w - 88), y - 13),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.92),
          rtl: false,
        );
        _axis.add((y, sym.fmt(price), 'T $label', color));
      }

      tTarget(signal.entry, 'ENTRY', const Color(0xFFE8F1FF), width: 1.5);
      tTarget(signal.stopLoss, 'SL', _down);
      tTarget(signal.tp1, 'TP1 1.0R', const Color(0xFF38BDF8));
      tTarget(signal.tp2, 'TP2 2.0R', const Color(0xFF22C55E), width: 1.4);
    }

    // ── GH v14: خطة صفقة احترافية — مناطق واضحة ومستويات قابلة للقراءة.
    if (L.edgeCore && latestVisibleEdge != null) {
      final e = latestVisibleEdge!;
      final startX = math.max(0.0, xOf(e.index.toDouble()) - barW / 2);
      final endX = w;
      final green = const Color(0xFF16C784);
      final red = const Color(0xFFEA3943);
      final entryColor = const Color(0xFF60A5FA);
      final directionColor = e.isBuy ? green : red;
      final entryY = yOf(e.entry);
      final tp3Y = yOf(e.tp3);
      final stopY = yOf(e.stopLoss);
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      final targetTop = math.min(entryY, tp3Y);
      final targetBottom = math.max(entryY, tp3Y);
      final stopTop = math.min(entryY, stopY);
      final stopBottom = math.max(entryY, stopY);
      final targetRect = Rect.fromLTRB(startX, targetTop, endX, targetBottom);
      final stopRect = Rect.fromLTRB(startX, stopTop, endX, stopBottom);
      canvas.drawRect(
        targetRect,
        Paint()..color = green.withValues(alpha: 0.075),
      );
      canvas.drawRect(stopRect, Paint()..color = red.withValues(alpha: 0.065));

      void ghLevel(
        double price,
        String label,
        Color color, {
        double width = 1.1,
      }) {
        if (!inY(price)) return;
        final y = yOf(price);
        _dashed(
          canvas,
          startX,
          endX,
          y,
          Paint()
            ..color = color.withValues(alpha: 0.88)
            ..strokeWidth = width,
          dash: 7,
          gap: 4,
        );
        _txt(
          canvas,
          'GH $label  ${sym.fmt(price)}',
          Offset(math.max(4.0, endX - 112), y - 12),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: color.withValues(alpha: 0.92),
        );
        _axis.add((y, sym.fmt(price), 'GH $label', color));
      }

      ghLevel(e.stopLoss, 'SL', red, width: 1.4);
      ghLevel(e.entry, 'ENTRY', entryColor, width: 1.6);
      ghLevel(e.tp1, 'TP1 1R', green);
      ghLevel(e.tp2, 'TP2 1.5R', green);
      ghLevel(e.tp3, 'TP3 2R', green, width: 1.4);

      // سهم اتجاه واضح عند شمعة الإشارة، مع نقطة دخول مركزية.
      final markerY = e.isBuy
          ? yOf(c[e.index].low) + 18
          : yOf(c[e.index].high) - 18;
      final marker = Path();
      if (e.isBuy) {
        marker
          ..moveTo(startX, markerY - 12)
          ..lineTo(startX - 8, markerY + 2)
          ..lineTo(startX + 8, markerY + 2)
          ..close();
      } else {
        marker
          ..moveTo(startX, markerY + 12)
          ..lineTo(startX - 8, markerY - 2)
          ..lineTo(startX + 8, markerY - 2)
          ..close();
      }
      canvas.drawPath(
        marker,
        Paint()..color = directionColor.withValues(alpha: 0.95),
      );
      canvas.drawCircle(
        Offset(startX, entryY),
        6,
        Paint()..color = directionColor.withValues(alpha: 0.18),
      );
      canvas.drawCircle(
        Offset(startX, entryY),
        3,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(startX, entryY),
        2,
        Paint()..color = directionColor,
      );

      // بطاقة تعريف صغيرة بدل النص العائم القديم.
      final badgeY = (entryY - 34).clamp(4.0, h - 22).toDouble();
      _txt(
        canvas,
        e.isBuy ? 'GH  BUY  •  خطة 2R' : 'GH  SELL  •  خطة 2R',
        Offset(math.max(4.0, startX + 12), badgeY),
        color: Colors.white,
        size: 9,
        bold: true,
        bg: directionColor.withValues(alpha: 0.92),
      );
      canvas.restore();
    }

    // ── CD: اتجاه شمعة اليوم من افتتاحها ثم دخول الفريم الأصغر.
    if (L.cd && cdSnapshot != null && cdSnapshot.dayOpen.isFinite) {
      final bullish = cdSnapshot.dayDirection > 0;
      final cdAccent = bullish
          ? const Color(0xFFF59E0B)
          : const Color(0xFFA78BFA);
      final openY = yOf(cdSnapshot.dayOpen);
      // الخط المتحرك الرئيسي: لونه يتبع اتجاه شمعة اليوم، ويتغير سطوعه
      // قليلًا عند تباطؤ الحركة بدل تبديل الاتجاه مع كل شمعة صغيرة.
      for (
        var i = math.max(i0, 1).toInt();
        i < i1 && i + 1 < cdSnapshot.flowLine.length;
        i++
      ) {
        final p0 = cdSnapshot.flowLine[i], p1 = cdSnapshot.flowLine[i + 1];
        if (!p0.isFinite || !p1.isFinite) continue;
        final rising = p1 >= p0;
        final lineColor = bullish
            ? (rising ? const Color(0xFFF59E0B) : const Color(0xFFFBBF24))
            : (rising ? const Color(0xFFC4B5FD) : const Color(0xFFA78BFA));
        canvas.drawLine(
          Offset(xOf(i.toDouble()), yOf(p0)),
          Offset(xOf((i + 1).toDouble()), yOf(p1)),
          Paint()
            ..color = lineColor.withValues(alpha: .24)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          Offset(xOf(i.toDouble()), yOf(p0)),
          Offset(xOf((i + 1).toDouble()), yOf(p1)),
          Paint()
            ..color = lineColor
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
      }
      if (inY(cdSnapshot.dayOpen)) {
        _dashed(
          canvas,
          0,
          w,
          openY,
          Paint()
            ..color = cdAccent.withValues(alpha: .86)
            ..strokeWidth = 1.1,
          dash: 6,
          gap: 4,
        );
        _txt(
          canvas,
          bullish ? 'CD DAILY BULLISH • OPEN' : 'CD DAILY BEARISH • OPEN',
          Offset(math.max(4.0, w - 150), openY - 13),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: cdAccent.withValues(alpha: .9),
        );
      }
      final s = latestVisibleCd;
      if (s != null) {
        final startX = math.max(0.0, xOf(s.index.toDouble()) - barW / 2);
        final entryY = yOf(s.entry), stopY = yOf(s.stopLoss), tp3Y = yOf(s.tp3);
        canvas.drawRect(
          Rect.fromLTRB(
            startX,
            math.min(entryY, tp3Y),
            w,
            math.max(entryY, tp3Y),
          ),
          Paint()..color = const Color(0xFF22D3EE).withValues(alpha: .065),
        );
        canvas.drawRect(
          Rect.fromLTRB(
            startX,
            math.min(entryY, stopY),
            w,
            math.max(entryY, stopY),
          ),
          Paint()..color = const Color(0xFFFB7185).withValues(alpha: .055),
        );
        void cdLevel(
          double price,
          String label,
          Color color, {
          double width = 1.1,
        }) {
          if (!inY(price)) return;
          final y = yOf(price);
          _dashed(
            canvas,
            startX,
            w,
            y,
            Paint()
              ..color = color.withValues(alpha: .9)
              ..strokeWidth = width,
            dash: 7,
            gap: 4,
          );
          _txt(
            canvas,
            'CD $label  ${sym.fmt(price)}',
            Offset(math.max(4.0, w - 122), y - 12),
            color: Colors.white,
            size: 8.5,
            bold: true,
            bg: color.withValues(alpha: .92),
          );
          _axis.add((y, sym.fmt(price), 'CD $label', color));
        }

        cdLevel(s.stopLoss, 'SL', const Color(0xFFFB7185), width: 1.35);
        cdLevel(s.entry, 'ENTRY', cdAccent, width: 1.55);
        cdLevel(s.tp1, 'TP1 1R', const Color(0xFF22D3EE));
        cdLevel(s.tp2, 'TP2 1.5R', const Color(0xFF22D3EE));
        cdLevel(s.tp3, 'TP3 2R', const Color(0xFF22D3EE), width: 1.35);
        final markerY = s.isBuy
            ? yOf(c[s.index].low) + 18
            : yOf(c[s.index].high) - 18;
        final marker = Path();
        if (s.isBuy) {
          marker
            ..moveTo(startX, markerY - 12)
            ..lineTo(startX - 8, markerY + 2)
            ..lineTo(startX + 8, markerY + 2)
            ..close();
        } else {
          marker
            ..moveTo(startX, markerY + 12)
            ..lineTo(startX - 8, markerY - 2)
            ..lineTo(startX + 8, markerY - 2)
            ..close();
        }
        canvas.drawPath(
          marker,
          Paint()..color = cdAccent.withValues(alpha: .95),
        );
        final diamond = Path()
          ..moveTo(startX, entryY - 8)
          ..lineTo(startX + 8, entryY)
          ..lineTo(startX, entryY + 8)
          ..lineTo(startX - 8, entryY)
          ..close();
        canvas.drawPath(
          diamond,
          Paint()
            ..color = AppColors.bg
            ..style = PaintingStyle.fill,
        );
        canvas.drawPath(
          diamond,
          Paint()
            ..color = cdAccent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        _txt(
          canvas,
          s.isBuy ? 'CD BUY • DAILY BULLISH' : 'CD SELL • DAILY BEARISH',
          Offset(
            math.max(4.0, startX + 12),
            (entryY - 34).clamp(4.0, h - 22).toDouble(),
          ),
          color: Colors.white,
          size: 9,
          bold: true,
          bg: cdAccent.withValues(alpha: .92),
        );
      }
    }

    // ── علامة مائية
    _txt(
      canvas,
      '${sym.code}  ${tf.toUpperCase()}',
      Offset(w / 2 - 70, h / 2 - 16),
      color: AppColors.accent.withOpacity(0.045),
      size: 26,
      bold: true,
    );

    // ── شبكة + محور السعر بخطوات منتظمة
    // شبكة أهدأ
    final gridP = Paint()
      ..color = AppColors.border.withOpacity(0.28)
      ..strokeWidth = 0.7;
    final step = _niceStep((hi - lo) / 7);
    // لا نكتب رقم المحور تحت لافتة السعر الحالي والعدّاد (حتى لا يتداخلا)
    final lastPy = yOf(c.last.close).clamp(0.0, h - 26).toDouble();
    for (var p = (lo / step).ceil() * step; p <= hi; p += step) {
      final y = yOf(p);
      canvas.drawLine(Offset(0, y), Offset(w, y), gridP);
      if (y > lastPy - 16 && y < lastPy + 26) continue;
      if (y < 16) continue; // تحت شريط الأسعار العلوي
      _txt(canvas, sym.fmt(p), Offset(w + 4, y - 6));
    }
    // خطوط زمنية عمودية + محور الوقت
    final tStep = math.max(1, (75 / barW).ceil());
    DateTime? prevLabel;
    for (var i = i0; i <= i1; i++) {
      if (i % tStep != 0) continue;
      final x = xOf(i.toDouble());
      canvas.drawLine(Offset(x, 0), Offset(x, fullH), gridP);
      final t = c[i].time;
      final newDay = prevLabel != null && prevLabel.day != t.day;
      _txt(
        canvas,
        newDay && tf != '1d' ? _date(t) : _time(t),
        Offset(x - 14, fullH + 4),
        color: newDay ? AppColors.text : AppColors.muted,
        bold: newDay,
      );
      prevLabel = t;
    }
    // فاصل الأيام (على الفريمات اليومية الداخلية): خط متقطع خفيف عند بداية كل يوم
    if (tf != '1d' && tf != '4h') {
      final sepP = Paint()
        ..color = AppColors.gold.withOpacity(0.16)
        ..strokeWidth = 1;
      for (var i = math.max(i0, 1); i <= i1; i++) {
        if (c[i].time.day == c[i - 1].time.day) continue;
        final x = xOf(i - 0.5);
        for (var y = 0.0; y < fullH; y += 8) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x, math.min(y + 4, fullH)),
            sepP,
          );
        }
      }
    }
    canvas.drawLine(
      Offset(w, 0),
      Offset(w, fullH),
      Paint()..color = AppColors.border,
    );
    if (subH > 0) {
      canvas.drawLine(
        Offset(0, h),
        Offset(size.width, h),
        Paint()..color = AppColors.border,
      );
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

    // ── أعمدة الحجم (أسفل منطقة السعر)
    if (hasVol) {
      double maxV = 0;
      for (var i = i0; i <= i1; i++) {
        maxV = math.max(maxV, c[i].volume);
      }
      final vw = math.max(1.0, barW * 0.7);
      for (var i = i0; i <= i1 && maxV > 0; i++) {
        final x = xOf(i.toDouble());
        final vh = h * 0.16 * c[i].volume / maxV;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x - vw / 2, h - vh, x + vw / 2, h),
            topLeft: const Radius.circular(1.5),
            topRight: const Radius.circular(1.5),
          ),
          Paint()
            ..color = (c[i].close >= c[i].open ? _up : _down).withOpacity(0.22),
        );
      }
    }

    // ── volume profile histogram (right side)
    if (L.vp && s != null && s!.vpBins.isNotEmpty) {
      double maxW = 0;
      for (final b in s!.vpBins) {
        maxW = math.max(maxW, b.w);
      }
      for (final b in s!.vpBins) {
        if (b.hi < lo || b.lo > hi || maxW <= 0) continue;
        final y1 = yOf(math.min(b.hi, hi)), y2 = yOf(math.max(b.lo, lo));
        final bw = w * 0.20 * b.w / maxW;
        final isPoc = !s!.poc.isNaN && s!.poc >= b.lo && s!.poc <= b.hi;
        canvas.drawRect(
          Rect.fromLTRB(w - bw, y1 + 0.5, w, y2 - 0.5),
          Paint()
            ..color = const Color(0xFFA06BFF).withOpacity(isPoc ? 0.55 : 0.25),
        );
      }
    }

    // ── Standalone Point of Control level; independent of Volume Profile.
    if (L.poc && s != null && s!.poc.isFinite && inY(s!.poc)) {
      final pocY = yOf(s!.poc);
      const pocColor = Color(0xFFB388FF);
      _dashed(
        canvas,
        0,
        w,
        pocY,
        Paint()
          ..color = pocColor.withValues(alpha: 0.95)
          ..strokeWidth = 1.7,
        dash: 7,
        gap: 4,
      );
      _txt(
        canvas,
        'POC',
        Offset(w - 48, pocY - 15),
        color: Colors.white,
        size: 10,
        bold: true,
        bg: pocColor.withValues(alpha: 0.92),
      );
      _axis.add((pocY, sym.fmt(s!.poc), 'POC', pocColor));
    }

    // ── zones (OB / FVG / S&R / EQH-EQL)
    if (L.zones && s != null) {
      for (final z in s!.zones) {
        if (z.top < lo || z.bottom > hi) continue;
        final idx = _idxOf(z.t1);
        final x1 = math.max(0.0, xOf(idx.toDouble()) - barW / 2);
        if (x1 > w) continue;
        Color col;
        if (z.kind == 'FVG') {
          col = AppColors.gold;
        } else if (z.kind == 'SR') {
          col = z.bias > 0 ? AppColors.accent : const Color(0xFFFF7850);
        } else if (z.kind == 'EQH' || z.kind == 'EQL') {
          col = const Color(0xFFC8C8DC);
        } else {
          col = z.bias > 0 ? _up : _down;
        }
        final y1 = yOf(z.top), y2 = yOf(z.bottom);
        final r = Rect.fromLTRB(x1, y1, w, math.max(y2, y1 + 2));
        canvas.drawRect(r, Paint()..color = col.withOpacity(0.16));
        canvas.drawRect(
          r,
          Paint()
            ..color = col.withOpacity(0.7)
            ..style = PaintingStyle.stroke,
        );
        _txt(canvas, z.label, Offset(x1 + 4, y1 + 1), color: col, size: 9);
      }
    }

    // ── Fibonacci
    if (L.fib && s != null && s!.fibs.isNotEmpty) {
      double? p618, p786;
      for (final f in s!.fibs) {
        if (f.ratio == 0.618) p618 = f.price;
        if (f.ratio == 0.786) p786 = f.price;
      }
      if (p618 != null && p786 != null) {
        final y1 = yOf(math.max(p618, p786)), y2 = yOf(math.min(p618, p786));
        canvas.drawRect(
          Rect.fromLTRB(0, y1, w, y2),
          Paint()..color = AppColors.gold.withOpacity(0.08),
        );
      }
      for (final f in s!.fibs) {
        if (!inY(f.price)) continue;
        final y = yOf(f.price);
        final key = f.ratio == 0.5 || f.ratio == 0.618 || f.ratio == 0.786;
        _dashed(
          canvas,
          0,
          w,
          y,
          Paint()
            ..color = AppColors.gold.withOpacity(key ? 0.8 : 0.4)
            ..strokeWidth = key ? 1.2 : 0.8,
        );
        _txt(
          canvas,
          'Fib ${f.ratio}  ${sym.fmt(f.price)}',
          Offset(4, y - 11),
          color: AppColors.gold.withOpacity(0.9),
          size: 9,
        );
      }
    }

    // ── الدعم والمقاومة (المقاومة العليا والدعم السفلي أوضح، وتظهر على حافة الشارت لو خارج المدى)
    if (L.sr && c.length >= 40) {
      for (final l in srLevels(c)) {
        final col = l.resistance ? _down : _up;
        final name = l.major
            ? (l.resistance ? 'مقاومة عليا' : 'دعم سفلي')
            : (l.resistance ? 'مقاومة' : 'دعم');
        final label =
            '$name ${sym.fmt(l.price)}${l.touches > 1 ? '  ×${l.touches}' : ''}';
        if (!inY(l.price)) {
          if (!l.major) continue;
          // خارج المدى المرئي: علامة على الحافة
          final above = l.price > hi;
          final yy = above ? 50.0 : h - 20;
          _txt(
            canvas,
            '$label (${above ? 'فوق' : 'تحت'} الشاشة)',
            Offset(w - 72, yy),
            color: col,
            size: 10,
            bold: true,
            rtl: true,
            bg: Colors.black87,
            endAt: true,
          );
          continue;
        }
        final yT = yOf(l.hi), yB = yOf(l.lo);
        canvas.drawRect(
          Rect.fromLTRB(0, math.min(yT, yB) - 1.5, w, math.max(yT, yB) + 1.5),
          Paint()
            ..color = col.withOpacity(
              l.major ? 0.22 : 0.08 + 0.03 * math.min(3, l.touches - 1),
            ),
        );
        final y = yOf(l.price);
        canvas.drawLine(
          Offset(0, y),
          Offset(w, y),
          Paint()
            ..color = col.withOpacity(l.major ? 1 : 0.6)
            ..strokeWidth = l.major ? 2.2 : (l.touches >= 3 ? 1.3 : 0.9),
        );
        _txt(
          canvas,
          label,
          Offset(w - 72, y - (l.major ? 15 : 13)),
          color: col,
          size: l.major ? 11 : 9.5,
          bold: true,
          rtl: true,
          bg: Colors.black54,
          endAt: true,
        );
      }
    }

    // ── key levels (PDH/PDL, Asia, London, POC, VWAP ...)
    if (L.levels && s != null) {
      for (final k in s!.keyLevels) {
        if (k.kind == 'vwap' ||
            (L.poc && k.kind == 'vp' && k.name == 'POC') ||
            !inY(k.price))
          continue;
        final col = k.kind == 'vp'
            ? const Color(0xFFA06BFF)
            : k.kind == 'session'
            ? const Color(0xFF4FC3F7)
            : AppColors.muted;
        final y = yOf(k.price);
        _dashed(
          canvas,
          0,
          w,
          y,
          Paint()
            ..color = col.withOpacity(0.8)
            ..strokeWidth = 1,
          dash: 2,
          gap: 3,
        );
        _txt(canvas, k.name, Offset(w - 62, y - 11), color: col, size: 9);
      }
    }

    // ── VWAP
    if (L.vwap && s != null && s!.vwap.isNotEmpty) {
      final path = Path();
      var open = false;
      for (var i = i0; i <= i1 && i < s!.vwap.length; i++) {
        final v = s!.vwap[i];
        if (v.isNaN) {
          open = false;
          continue;
        }
        final o = Offset(xOf(i.toDouble()), yOf(v));
        if (open) {
          path.lineTo(o.dx, o.dy);
        } else {
          path.moveTo(o.dx, o.dy);
          open = true;
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFFFD54F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // ── Chandelier Exit lines
    if (L.ce && s != null) {
      void line(List<double> arr, Color col) {
        final path = Path();
        var open = false;
        for (var i = i0; i <= i1 && i < arr.length; i++) {
          final v = arr[i];
          if (v.isNaN) {
            open = false;
            continue;
          }
          final o = Offset(xOf(i.toDouble()), yOf(v));
          if (open) {
            path.lineTo(o.dx, o.dy);
          } else {
            path.moveTo(o.dx, o.dy);
            open = true;
          }
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }

      line(s!.ceLong, _up);
      line(s!.ceShort, _down);
    }

    // ── EMA 20 / 50 / 200
    if (L.ema && f != null) {
      void ln(List<double> arr, Color col, double sw) {
        final path = Path();
        var open = false;
        for (var i = i0; i <= i1 && i < arr.length; i++) {
          final v = arr[i];
          if (v.isNaN) {
            open = false;
            continue;
          }
          final o = Offset(xOf(i.toDouble()), yOf(v));
          if (open) {
            path.lineTo(o.dx, o.dy);
          } else {
            path.moveTo(o.dx, o.dy);
            open = true;
          }
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = sw,
        );
      }

      ln(f!.ema20, const Color(0xFF4FC3F7), 1.2);
      ln(f!.ema50, const Color(0xFFFFB74D), 1.4);
      ln(f!.ema200, const Color(0xFFE040FB), 1.6);
    }

    // ── شريط SM (8 متوسطات): أخضر صاعد، أحمر هابط، رمادي متشابك
    if (L.sm || L.km) {
      final rib = smRibbon(c);
      final rd = smDirFast(rib, n);
      Color col(int i) => rd[i] > 0
          ? const Color(0xFF00C853)
          : rd[i] < 0
          ? const Color(0xFFFF1744)
          : AppColors.muted;
      for (var i = math.max(i0, 1); i <= i1; i++) {
        final top = rib.first[i],
            bot = rib.last[i],
            top0 = rib.first[i - 1],
            bot0 = rib.last[i - 1];
        if (top.isNaN || bot.isNaN || top0.isNaN || bot0.isNaN) continue;
        final x0 = xOf(i - 1.0), x1 = xOf(i.toDouble());
        final fill = Path()
          ..moveTo(x0, yOf(top0))
          ..lineTo(x1, yOf(top))
          ..lineTo(x1, yOf(bot))
          ..lineTo(x0, yOf(bot0))
          ..close();
        canvas.drawPath(fill, Paint()..color = col(i).withOpacity(0.10));
        // بداية لون جديد للشريط (أخضر بعد أحمر أو العكس، متجاهلين الرمادي بينهما)
        if (rd[i] != 0 && rd[i - 1] != rd[i]) {
          var prev = 0;
          for (var q = i - 1; q >= 0 && q >= i - 300; q--) {
            if (rd[q] != 0) {
              prev = rd[q];
              break;
            }
          }
          if (prev == -rd[i]) {
            final up = rd[i] > 0;
            final cc = up ? const Color(0xFF00C853) : const Color(0xFFFF1744);
            final yy = up
                ? yOf(math.min(bot, c[i].low)) + 10
                : yOf(math.max(top, c[i].high)) - 10;
            final tri = Path();
            if (up) {
              tri
                ..moveTo(x1, yy)
                ..lineTo(x1 - 6, yy + 9)
                ..lineTo(x1 + 6, yy + 9)
                ..close();
            } else {
              tri
                ..moveTo(x1, yy)
                ..lineTo(x1 - 6, yy - 9)
                ..lineTo(x1 + 6, yy - 9)
                ..close();
            }
            canvas.drawPath(tri, Paint()..color = cc);
            final tp = TextPainter(
              text: TextSpan(
                text: up ? 'بداية صعود' : 'بداية هبوط',
                style: TextStyle(
                  fontFamily: chartFont,
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
              textDirection: TextDirection.rtl,
            )..layout();
            final ty = up ? yy + 11 : yy - 11 - tp.height - 2;
            final tx = (x1 - tp.width / 2)
                .clamp(4.0, math.max(4.0, w - tp.width - 4))
                .toDouble();
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(tx - 4, ty, tp.width + 8, tp.height + 2),
                const Radius.circular(4),
              ),
              Paint()..color = cc.withOpacity(0.85),
            );
            tp.paint(canvas, Offset(tx, ty + 1));
          }
        }
        for (final r in rib) {
          if (r[i].isNaN || r[i - 1].isNaN) continue;
          canvas.drawLine(
            Offset(x0, yOf(r[i - 1])),
            Offset(x1, yOf(r[i])),
            Paint()
              ..color = col(i).withOpacity(0.55)
              ..strokeWidth = 1,
          );
        }
      }
    }

    // ── AAB Algo: مناطق الانعكاس + خط الاتجاه
    if (_algoOn) {
      final a = al!;
      final zp = Paint()
        ..color = AppColors.accent.withOpacity(0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (final z in [a.zoneHi, a.zoneLo]) {
        final p = Path();
        var open = false;
        for (var i = i0; i <= i1 && i < z.length; i++) {
          if (z[i].isNaN) {
            open = false;
            continue;
          }
          final o = Offset(xOf(i.toDouble()), yOf(z[i]));
          open ? p.lineTo(o.dx, o.dy) : p.moveTo(o.dx, o.dy);
          open = true;
        }
        canvas.drawPath(p, zp);
      }
      // خط الاتجاه بلون الاتجاه + تظليل خفيف بينه وبين السعر
      for (var i = math.max(i0, 1); i <= i1 && i < a.line.length; i++) {
        final l0 = a.line[i - 1], l1 = a.line[i];
        if (l0.isNaN || l1.isNaN || a.trend[i] != a.trend[i - 1]) continue;
        final col = a.trend[i] > 0 ? _up : _down;
        final x0 = xOf(i - 1.0), x1 = xOf(i.toDouble());
        final fill = Path()
          ..moveTo(x0, yOf(l0))
          ..lineTo(x1, yOf(l1))
          ..lineTo(x1, yOf(c[i].close))
          ..lineTo(x0, yOf(c[i - 1].close))
          ..close();
        canvas.drawPath(fill, Paint()..color = col.withOpacity(0.07));
        canvas.drawLine(
          Offset(x0, yOf(l0)),
          Offset(x1, yOf(l1)),
          Paint()
            ..color = col
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // ── نطاق ZA للعرض فقط: VWMA20/ATR14 أساساً، وVWMA120/ATR84 على H4.
    if (L.za) {
      final firstBand = math.max(1, i0 - 1).toInt();
      final mids = <int, double>{},
          atrs = <int, double>{},
          states = <int, int>{};
      for (var i = firstBand; i <= i1; i++) {
        mids[i] = _zaVwmaAt(i);
        atrs[i] = _zaAtrAt(i);
        states[i] = _zaTrendAt(i);
      }
      Color bandColor(int state) => state > 0
          ? const Color(0xFF27D6A0)
          : state < 0
          ? const Color(0xFFFF657A)
          : const Color(0xFF9AA4B2);
      for (var i = math.max(firstBand + 1, i0).toInt(); i <= i1; i++) {
        final mid0 = mids[i - 1], mid1 = mids[i];
        final a0 = atrs[i - 1], a1 = atrs[i];
        if (mid0 == null ||
            mid1 == null ||
            a0 == null ||
            a1 == null ||
            !mid0.isFinite ||
            !mid1.isFinite ||
            !a0.isFinite ||
            !a1.isFinite)
          continue;
        final x0 = xOf((i - 1).toDouble()), x1 = xOf(i.toDouble());
        final width0 = a0 * 0.75, width1 = a1 * 0.75;
        final fill = Path()
          ..moveTo(x0, yOf(mid0 + width0))
          ..lineTo(x1, yOf(mid1 + width1))
          ..lineTo(x1, yOf(mid1 - width1))
          ..lineTo(x0, yOf(mid0 - width0))
          ..close();
        final color = bandColor(states[i] ?? 0);
        canvas.drawPath(fill, Paint()..color = color.withOpacity(0.075));
        canvas.drawLine(
          Offset(x0, yOf(mid0)),
          Offset(x1, yOf(mid1)),
          Paint()
            ..color = color.withOpacity(0.82)
            ..strokeWidth = 1.35,
        );
        canvas.drawLine(
          Offset(x0, yOf(mid0 + width0)),
          Offset(x1, yOf(mid1 + width1)),
          Paint()
            ..color = color.withOpacity(0.38)
            ..strokeWidth = 0.8,
        );
        canvas.drawLine(
          Offset(x0, yOf(mid0 - width0)),
          Offset(x1, yOf(mid1 - width1)),
          Paint()
            ..color = color.withOpacity(0.38)
            ..strokeWidth = 0.8,
        );
      }
    }

    if (L.orFlow && orFlow != null) {
      _paintOrFlowBand(canvas, orFlow!, xOf, yOf, i0, i1, w, h);
    }

    // ── السعر: شموع / Heikin Ashi / خطي
    if (L.type == 'line') {
      final path = Path(), area = Path();
      for (var i = i0; i <= i1; i++) {
        final o = Offset(xOf(i.toDouble()), yOf(c[i].close));
        if (i == i0) {
          path.moveTo(o.dx, o.dy);
          area.moveTo(o.dx, h);
          area.lineTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
          area.lineTo(o.dx, o.dy);
        }
      }
      area.lineTo(xOf(i1.toDouble()), h);
      area.close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.accent.withOpacity(0.28),
              AppColors.accent.withOpacity(0),
            ],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    } else {
      final bodyW = math.max(1.0, barW * 0.72);
      final upP = Paint()..color = _up, dnP = Paint()..color = _down;
      final wickUp = Paint()
        ..color = _up
        ..strokeWidth = math.max(1.0, barW * 0.08);
      final wickDn = Paint()
        ..color = _down
        ..strokeWidth = math.max(1.0, barW * 0.08);
      // Edge Algo phase overlay (heuristic, close-confirmed):
      // compression = accumulation, wick beyond prior range + close back inside = manipulation,
      // close beyond prior range = distribution/expansion. This is an approximation of the video.
      if (_elgoOn && n >= 22) {
        var prevPhase = -1;
        for (var i = i0; i <= i1; i++) {
          if (i < 20) continue;
          var rangeHigh = -double.infinity, rangeLow = double.infinity;
          var avgRange = 0.0;
          for (var j = i - 20; j < i; j++) {
            rangeHigh = math.max(rangeHigh, c[j].high);
            rangeLow = math.min(rangeLow, c[j].low);
          }
          for (var j = i - 14; j < i; j++) {
            avgRange += c[j].high - c[j].low;
          }
          avgRange /= 14;
          final bar = c[i];
          final sweptHigh = bar.high > rangeHigh && bar.close <= rangeHigh;
          final sweptLow = bar.low < rangeLow && bar.close >= rangeLow;
          final breakout = bar.close > rangeHigh || bar.close < rangeLow;
          final compressed =
              avgRange > 0 && (rangeHigh - rangeLow) <= avgRange * 5.0;
          final phase = (sweptHigh || sweptLow)
              ? 1
              : breakout
              ? 2
              : compressed
              ? 0
              : -1;
          final color = phase == 0
              ? const Color(0xFFFFC857)
              : phase == 1
              ? const Color(0xFFFF8A3D)
              : const Color(0xFFE85D68);
          if (phase >= 0) {
            final x = xOf(i.toDouble());
            canvas.drawRect(
              Rect.fromLTRB(x - barW / 2, 0, x + barW / 2, h),
              Paint()..color = color.withOpacity(phase == 1 ? 0.10 : 0.045),
            );
            if (phase != prevPhase && barW >= 5) {
              final label = phase == 0
                  ? 'تجميع'
                  : phase == 1
                  ? 'سحب سيولة'
                  : (bar.close > rangeHigh ? 'انطلاق صاعد' : 'انطلاق هابط');
              _txt(
                canvas,
                label,
                Offset(x - 20, 6),
                color: color,
                size: 8,
                bold: true,
                bg: const Color(0xCC111117),
                rtl: true,
              );
            }
          }
          prevPhase = phase;
        }
      }
      // الشمعة الحية: الإغلاق يتحرك بنعومة نحو السعر الجديد
      var liveClose = k[n - 1].close;
      final smo2 = sm;
      if (smo2 != null && L.type == 'candle' && i1 == n - 1) {
        final ts = k[n - 1].time.millisecondsSinceEpoch;
        if (smo2.closeTs != ts || smo2.close.isNaN) {
          smo2
            ..closeTs = ts
            ..close = liveClose;
        } else {
          final d = liveClose - smo2.close;
          final a = (k[n - 1].high - k[n - 1].low).abs();
          if (d.abs() > math.max(1e-9, a * 0.01)) {
            smo2.close += d * 0.3;
            smo2.moving = true;
            smo2.onMove?.call();
          } else {
            smo2.close = liveClose;
          }
          liveClose = smo2.close;
        }
      }
      for (var i = i0; i <= i1; i++) {
        final q0 = k[i];
        final q = i == n - 1 && liveClose != q0.close
            ? Candle(q0.time, q0.open, q0.high, q0.low, liveClose, q0.volume)
            : q0;
        final x = xOf(i.toDouble());
        final bull = q.close >= q.open;
        if (_algoOn && i < al!.trend.length && al!.trend[i] != 0) {
          // تلوين AAB Algo: لون الاتجاه ودرجته حسب قوته
          final col = (al!.trend[i] > 0 ? _algoUp : _algoDn)[al!.power[i]];
          final fill = Paint()..color = bull ? col : col.withOpacity(0.55);
          canvas.drawLine(
            Offset(x, yOf(q.high)),
            Offset(x, yOf(q.low)),
            Paint()
              ..color = col
              ..strokeWidth = math.max(1.0, barW * 0.08),
          );
          final yo = yOf(q.open), yc = yOf(q.close);
          final top = math.min(yo, yc), bot = math.max(yo, yc);
          canvas.drawRect(
            Rect.fromLTRB(
              x - bodyW / 2,
              top,
              x + bodyW / 2,
              math.max(bot, top + 1),
            ),
            fill,
          );
          continue;
        }
        canvas.drawLine(
          Offset(x, yOf(q.high)),
          Offset(x, yOf(q.low)),
          bull ? wickUp : wickDn,
        );
        final yo = yOf(q.open), yc = yOf(q.close);
        final top = math.min(yo, yc), bot = math.max(yo, yc);
        final r = Rect.fromLTRB(
          x - bodyW / 2,
          top,
          x + bodyW / 2,
          math.max(bot, top + 1),
        );
        if (barW >= 6) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(1.2)),
            bull ? upP : dnP,
          );
        } else {
          canvas.drawRect(r, bull ? upP : dnP);
        }
      }
    }

    // ── PO: rolling volume POC with confirmed retest arrows.
    if (poResult != null) {
      // Keep the moving POC line white regardless of price position.
      for (var i = math.max(i0, 1); i <= i1; i++) {
        final previousPoc = poResult.poc[i - 1];
        final currentPoc = poResult.poc[i];
        if (!previousPoc.isFinite || !currentPoc.isFinite) {
          continue;
        }
        canvas.drawLine(
          Offset(xOf((i - 1).toDouble()), yOf(previousPoc)),
          Offset(xOf(i.toDouble()), yOf(currentPoc)),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
      }

      for (final signal in poResult.signals) {
        if (signal.index < i0 || signal.index > i1) continue;
        final x = xOf(signal.index.toDouble());
        final pocY = yOf(signal.poc);
        final offset = math.max(
          14.0,
          math.min(24.0, signal.atr / (hi - lo) * h * 0.18),
        );
        final rawMarkerY = signal.isBuy ? pocY + offset : pocY - offset;
        final markerY = rawMarkerY.clamp(8.0, h - 8.0).toDouble();
        final color = signal.isBuy
            ? const Color(0xFF35D07F)
            : const Color(0xFFFF6677);
        canvas.drawLine(
          Offset(x, pocY),
          Offset(x, markerY),
          Paint()
            ..color = color.withOpacity(0.9)
            ..strokeWidth = 1.2,
        );
        final arrow = Path();
        if (signal.isBuy) {
          arrow
            ..moveTo(x, markerY - 6)
            ..lineTo(x - 5, markerY + 3)
            ..lineTo(x + 5, markerY + 3);
        } else {
          arrow
            ..moveTo(x, markerY + 6)
            ..lineTo(x - 5, markerY - 3)
            ..lineTo(x + 5, markerY - 3);
        }
        arrow.close();
        canvas.drawPath(arrow, Paint()..color = color);
      }
    }

    // ── أعلى وأدنى سعر في المدى الظاهر (مثل TradingView)
    if (L.type != 'line' && i1 > i0 + 5) {
      var hiI = i0, loI = i0;
      for (var i = i0; i <= i1; i++) {
        if (k[i].high > k[hiI].high) hiI = i;
        if (k[i].low < k[loI].low) loI = i;
      }
      void mark(int i, double p, bool top) {
        final x = xOf(i.toDouble()), y = yOf(p);
        final left = x > w * 0.6; // قرب الحافة اليمنى: النص على اليسار
        final tp = TextPainter(
          text: TextSpan(
            text: sym.fmt(p),
            style: TextStyle(
              fontFamily: chartFont,
              color: AppColors.text.withOpacity(0.85),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x2 = left ? x - 16 : x + 16;
        // لا يختبئ تحت سطر الأسعار والدقة أعلى الشارت
        final ty = math.max(58.0, y - tp.height / 2 + (top ? -2 : 2));
        canvas.drawLine(
          Offset(x + (left ? -2 : 2), y),
          Offset(x2, ty + tp.height / 2),
          Paint()
            ..color = AppColors.text.withOpacity(0.5)
            ..strokeWidth = 0.8,
        );
        tp.paint(canvas, Offset(left ? x2 - tp.width - 2 : x2 + 2, ty));
      }

      mark(hiI, k[hiI].high, true);
      mark(loI, k[loI].low, false);
    }

    // ── markers (CE flips, sweeps, S/R breaks) — من المحرك القديم، تُخفى مع المحرك الجديد
    if (s != null && f == null) {
      for (final m in s!.marks) {
        final idx = _idxOf(m.ts);
        if (idx < i0 || idx > i1 || c[idx].ts != m.ts) continue;
        final x = xOf(idx.toDouble());
        final col = m.bias > 0 ? _up : _down;
        final path = Path();
        if (m.bias > 0) {
          final y = yOf(c[idx].low) + 5;
          path
            ..moveTo(x, y)
            ..lineTo(x - 5, y + 9)
            ..lineTo(x + 5, y + 9)
            ..close();
          canvas.drawPath(path, Paint()..color = col);
          _txt(
            canvas,
            m.text,
            Offset(x - 10, y + 10),
            color: col,
            size: 8,
            bold: true,
          );
        } else {
          final y = yOf(c[idx].high) - 5;
          path
            ..moveTo(x, y)
            ..lineTo(x - 5, y - 9)
            ..lineTo(x + 5, y - 9)
            ..close();
          canvas.drawPath(path, Paint()..color = col);
          _txt(
            canvas,
            m.text,
            Offset(x - 10, y - 20),
            color: col,
            size: 8,
            bold: true,
          );
        }
      }
    }

    // ── أسهم Z: شراء ▲ تحت الشمعة، بيع ▼ فوقها
    if (zm != null && zm!.isNotEmpty) {
      for (final m in zm!) {
        final idx = _idxOf(m.ts);
        if (idx < i0 || idx > i1 || c[idx].ts != m.ts) continue;
        final x = xOf(idx.toDouble());
        final col = m.bias > 0 ? _up : _down;
        final path = Path();
        if (m.bias > 0) {
          final y = yOf(c[idx].low) + 14;
          path
            ..moveTo(x, y)
            ..lineTo(x - 6, y + 10)
            ..lineTo(x + 6, y + 10)
            ..close();
          canvas.drawPath(path, Paint()..color = col);
          _txt(
            canvas,
            'Z',
            Offset(x - 5, y + 11),
            color: col,
            size: 9,
            bold: true,
          );
        } else {
          final y = yOf(c[idx].high) - 14;
          path
            ..moveTo(x, y)
            ..lineTo(x - 6, y - 10)
            ..lineTo(x + 6, y - 10)
            ..close();
          canvas.drawPath(path, Paint()..color = col);
          _txt(
            canvas,
            'Z',
            Offset(x - 5, y - 22),
            color: col,
            size: 9,
            bold: true,
          );
        }
      }
    }

    // تعبئة الاتجاه بين EMA المحفز وبوابة الاتجاه، ثم رسم الخطين فوق الشموع.
    if (L.za) {
      for (var i = math.max(1, i0); i <= i1 && i < zaEma20.length; i++) {
        final fast0 = zaEma20[i - 1], fast1 = zaEma20[i];
        final slow0 = zaEma50[i - 1], slow1 = zaEma50[i];
        if (![fast0, fast1, slow0, slow1].every((v) => v.isFinite)) continue;
        final fill = Path()
          ..moveTo(xOf((i - 1).toDouble()), yOf(fast0))
          ..lineTo(xOf(i.toDouble()), yOf(fast1))
          ..lineTo(xOf(i.toDouble()), yOf(slow1))
          ..lineTo(xOf((i - 1).toDouble()), yOf(slow0))
          ..close();
        final color = fast1 >= slow1
            ? const Color(0xFF27D6A0)
            : const Color(0xFFFF657A);
        canvas.drawPath(fill, Paint()..color = color.withOpacity(0.12));
      }
      void drawZaEma(List<double> values, Color color, double width) {
        final path = Path();
        var open = false;
        for (var i = math.max(1, i0 - 1); i <= i1 && i < values.length; i++) {
          final prev = values[i - 1], current = values[i];
          if (!prev.isFinite || !current.isFinite) {
            open = false;
            continue;
          }
          final p0 = Offset(xOf((i - 1).toDouble()), yOf(prev));
          final p1 = Offset(xOf(i.toDouble()), yOf(current));
          if (!open) path.moveTo(p0.dx, p0.dy);
          path.lineTo(p1.dx, p1.dy);
          open = true;
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
      }

      drawZaEma(zaEma20, const Color(0xFF35C6B0), 1.8);
      drawZaEma(zaEma50, const Color(0xFFE5BD55), 1.8);
    }

    // ── أسهم ZA: بعد إغلاق شمعة العبور وتأكيد بوابة EMA للفريم الحالي.
    if (L.za && zam != null && zam!.isNotEmpty) {
      for (final m in zam!) {
        final idx = _idxOf(m.ts);
        if (idx < i0 || idx > i1 || c[idx].ts != m.ts) continue;
        final x = xOf(idx.toDouble());
        final col = m.bias > 0 ? _up : _down;
        final path = Path();
        if (m.bias > 0) {
          final y = yOf(c[idx].low) + 25;
          path
            ..moveTo(x, y)
            ..lineTo(x - 6, y + 10)
            ..lineTo(x + 6, y + 10)
            ..close();
          canvas.drawPath(path, Paint()..color = col);
          _txt(
            canvas,
            'ZA شراء',
            Offset(x - 20, y + 11),
            color: col,
            size: 9,
            bold: true,
            rtl: true,
          );
        } else {
          final y = yOf(c[idx].high) - 25;
          path
            ..moveTo(x, y)
            ..lineTo(x - 6, y - 10)
            ..lineTo(x + 6, y - 10)
            ..close();
          canvas.drawPath(path, Paint()..color = col);
          _txt(
            canvas,
            'ZA بيع',
            Offset(x - 20, y - 22),
            color: col,
            size: 9,
            bold: true,
            rtl: true,
          );
        }
      }

      // خطة مرجعية لآخر إشارة ظاهرة: دخول عند إغلاق شمعة الإشارة، وقف خلف ذيلها
      // بهامش 0.1 ATR وهدف 1.5R. هذه مستويات توضيحية وليست أوامر تداول.
      ChartMark? latestVisible;
      var latestIndex = -1;
      for (final m in zam!) {
        final idx = _idxOf(m.ts);
        if (idx >= i0 && idx <= i1 && c[idx].ts == m.ts && idx > latestIndex) {
          latestVisible = m;
          latestIndex = idx;
        }
      }
      if (latestVisible != null) {
        final m = latestVisible;
        final bar = c[latestIndex];
        final atrNow = _zaAtrAt(latestIndex);
        final entry = bar.close;
        final stop = m.bias > 0
            ? bar.low - atrNow * 0.1
            : bar.high + atrNow * 0.1;
        final risk = (entry - stop).abs();
        if (atrNow.isFinite && atrNow > 0 && risk.isFinite && risk > 0) {
          final target = entry + m.bias * risk * 1.5;
          final startX = xOf(latestIndex.toDouble());
          final endX = math.min(
            w - 4,
            xOf(math.min(i1, latestIndex + 14).toDouble()),
          );
          void planLine(double price, String tag, Color color) {
            final y = yOf(price);
            if (y < 1 || y > h - 1 || endX <= startX) return;
            _dashed(
              canvas,
              startX,
              endX,
              y,
              Paint()
                ..color = color.withOpacity(0.9)
                ..strokeWidth = 1.2,
              dash: 4,
              gap: 3,
            );
            _txt(
              canvas,
              '$tag ${sym.fmt(price)}',
              Offset(endX - 3, y - 11),
              color: color,
              size: 8.5,
              bold: true,
              rtl: true,
              bg: AppColors.bg.withOpacity(0.85),
              endAt: true,
            );
          }

          planLine(entry, 'دخول', const Color(0xFFE8EDF2));
          planLine(stop, 'وقف', _down);
          planLine(target, 'هدف 1.5R', _up);
        }
      }

      // لوحة حالة صغيرة مستقلة عن لوحة هيكل السوق العامة.
      final closedIndex = math.max(0, c.length - 2).toInt();
      final gateReady =
          closedIndex >= zaProfile.directionSlopeBars &&
          zaEma50[closedIndex].isFinite &&
          zaEma50[closedIndex - zaProfile.directionSlopeBars].isFinite;
      final trend = !gateReady
          ? 0
          : c[closedIndex].close > zaEma50[closedIndex] &&
                zaEma50[closedIndex] >
                    zaEma50[closedIndex - zaProfile.directionSlopeBars]
          ? 1
          : c[closedIndex].close < zaEma50[closedIndex] &&
                zaEma50[closedIndex] <
                    zaEma50[closedIndex - zaProfile.directionSlopeBars]
          ? -1
          : 0;
      final trendText = trend > 0
          ? 'صاعد'
          : trend < 0
          ? 'هابط'
          : 'غير متوافق';
      final trendColor = trend > 0
          ? const Color(0xFF27D6A0)
          : trend < 0
          ? const Color(0xFFFF657A)
          : const Color(0xFF9AA4B2);
      final panel = Rect.fromLTWH(8, 27, 176, 55);
      canvas.drawRRect(
        RRect.fromRectAndRadius(panel, const Radius.circular(7)),
        Paint()..color = const Color(0xDD11141B),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(panel, const Radius.circular(7)),
        Paint()
          ..color = trendColor.withOpacity(0.65)
          ..style = PaintingStyle.stroke,
      );
      _txt(
        canvas,
        'ZA  •  بوابة EMA${zaProfile.directionEmaPeriod}: $trendText',
        Offset(15, 31),
        color: trendColor,
        size: 10,
        bold: true,
        rtl: true,
      );
      _txt(
        canvas,
        'EMA${zaProfile.triggerEmaPeriod}: زناد الإغلاق',
        Offset(15, 48),
        color: const Color(0xFF35C6B0),
        size: 8.5,
        rtl: true,
      );
      _txt(
        canvas,
        'EMA${zaProfile.directionEmaPeriod}: بوابة الاتجاه',
        Offset(15, 63),
        color: const Color(0xFFE5BD55),
        size: 8.5,
        rtl: true,
      );
    }

    // ── مستويات Z الحالية: دخول ووقف وTP1 وTP2 + سهم الاتجاه على آخر شمعة
    // اعرض نقاطاً مؤكدة على الشموع المغلقة فقط؛ لا تومض أثناء تكوّن الشمعة الحالية.
    if (L.structureDots) {
      final closedCandles = c.length > 1 ? c.sublist(0, c.length - 1) : c;
      paintZDots(canvas, zDots(closedCandles), xOf, yOf);
    }
    final zrz = zres;
    if (zrz != null && zrz.lean != 0 && c.isNotEmpty) {
      final alpha = zrz.quality == 0 ? 0.45 : 1.0;
      final lastI = c.length - 1;
      final xs = xOf(lastI.toDouble());
      final xe = math.max(xOf(i1.toDouble()), xs + 90);
      if (xe > xs) {
        void level(double v, Color col, String tag) {
          if (v.isNaN || v == 0) return;
          final y = yOf(v);
          canvas.drawLine(
            Offset(xs, y),
            Offset(xe, y),
            Paint()
              ..color = col
              ..strokeWidth = 1,
          );
          _txt(
            canvas,
            '$tag ${sym.fmt(v)}',
            Offset(xe - 84, y - 12),
            color: col,
            size: 9,
            bold: true,
          );
        }

        level(zrz.entry, const Color(0xFFE6E6E6).withOpacity(alpha), 'دخول');
        level(zrz.sl, _down.withOpacity(alpha), 'وقف');
        level(zrz.tp1, _up.withOpacity(alpha), 'TP1');
        level(zrz.tp, _up.withOpacity(alpha), 'TP2');
      }
      final dirCol = (zrz.lean > 0 ? _up : _down).withOpacity(alpha);
      final x = xOf(lastI.toDouble());
      final path = Path();
      if (zrz.lean > 0) {
        final y = yOf(c[lastI].low) + 14;
        path
          ..moveTo(x, y)
          ..lineTo(x - 6, y + 10)
          ..lineTo(x + 6, y + 10)
          ..close();
        canvas.drawPath(path, Paint()..color = dirCol);
        _txt(
          canvas,
          'Z شراء',
          Offset(x - 18, y + 11),
          color: dirCol,
          size: 9,
          bold: true,
        );
      } else {
        final y = yOf(c[lastI].high) - 14;
        path
          ..moveTo(x, y)
          ..lineTo(x - 6, y - 10)
          ..lineTo(x + 6, y - 10)
          ..close();
        canvas.drawPath(path, Paint()..color = dirCol);
        _txt(
          canvas,
          'Z بيع',
          Offset(x - 18, y - 22),
          color: dirCol,
          size: 9,
          bold: true,
        );
      }
    }

    if (f != null) {
      _paintForecast(canvas, w, h, barW, xOf, yOf, inY, i0, i1);
    }
    if (L.alka && ak != null) {
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        ak!.signals,
        ak!.pending,
        'Alka',
        null,
      );
    }
    if (L.all && ar != null) {
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        ar!.signals,
        ar!.pending,
        'ALL',
        AppColors.gold,
      );
    }
    // صندوق صفقة SM المفتوحة (مثل DTC): أحمر للوقف، أخضر للأهداف
    // ── Mp / SM / KM / DM: نفس الإشارات بعد فلترة → علامة واحدة مشتركة على كل شمعة تذكر كل
    // المؤشرات المتفقة (مثل "Mp·SM·KM شراء") بدل رسمها فوق بعض. الترتيب من الأدق للأعم.
    final groups = <(String, AllResult)>[
      if (L.km && kmr != null) ('KM', kmr!),
      if (L.dm && dmr != null) ('DM', dmr!),
      if (L.st && str != null) ('ST', str!.res),
      if (L.sm && smr != null) ('SM', smr!),
      if (L.mp && mr != null) ('Mp', mr!),
      if (L.mp2 && mp2r != null) ('Mp2', mp2r!),
      if (L.prime && primer != null) ('Prime', primer!),
    ];
    if (groups.isNotEmpty) {
      final bySig = <(int, int), (PastSignal, String, List<String>)>{};
      final byPend = <(int, int), (PendingSetup, String, List<String>)>{};
      for (final (tag, r) in groups) {
        for (final (q, sg) in r.signals.indexed) {
          final key = (sg.i, sg.dir);
          final cur = bySig[key];
          if (cur == null) {
            bySig[key] = (sg, q < r.sources.length ? r.sources[q] : '', [tag]);
          } else {
            cur.$3.add(tag);
          }
        }
        for (final (q, p) in r.pending.indexed) {
          final key = (p.i, p.dir);
          final cur = byPend[key];
          if (cur == null) {
            byPend[key] = (
              p,
              q < r.pendingSrc.length ? r.pendingSrc[q] : '',
              [tag],
            );
          } else {
            cur.$3.add(tag);
          }
        }
      }
      // ترتيب العلامات داخل الاسم من الأعم للأدق: Mp·SM·KM
      const order = ['Mp', 'Mp2', 'SM', 'ST', 'DM', 'KM'];
      // ST يُظهر درجة ثقته بعد الأسماء (مثل "Mp·ST 58%")
      String nameOf(List<String> t, int i) {
        final j =
            (List.of(
                  t,
                )..sort((x, y) => order.indexOf(x).compareTo(order.indexOf(y))))
                .join('·');
        final cf = t.contains('ST') ? str?.conf[i] : null;
        return cf == null ? j : '$j ${(cf * 100).round()}%';
      }

      final keys = bySig.keys.toList()..sort((x, y) => x.$1.compareTo(y.$1));
      final sigs = [for (final k in keys) bySig[k]!.$1];
      final srcs = [for (final k in keys) bySig[k]!.$2];
      // إشارة SM القوية (شريط عريض، أو قاع أعلى، أو ضغط): ~61% بدل ~56%
      final smRib = L.sm && starr != null ? smRibbon(c) : null;
      final smAt = smRib == null ? null : atr(c, 14);
      bool strong(int i, int d, List<String> tags) =>
          smRib != null &&
          tags.contains('SM') &&
          smStrong(c, smRib, smAt!, starr!, i, d);
      final names = [
        for (final k in keys)
          '${(mr?.extra.contains(k.$1) ?? false) ? '+ ' : ''}${nameOf(bySig[k]!.$3, k.$1)}${strong(k.$1, k.$2, bySig[k]!.$3) ? ' قوي' : ''}',
      ];
      final pk = byPend.keys.toList();
      final pends = [for (final k in pk) byPend[k]!.$1];
      final pSrcs = [for (final k in pk) byPend[k]!.$2];
      final pNames = [for (final k in pk) nameOf(byPend[k]!.$3, k.$1)];
      // صندوق الصفقة المفتوحة (مرة واحدة)
      for (final sg in sigs.where(
        (x) => x.exitI < 0 && (L.sm || L.km || L.dm || L.st),
      )) {
        final x0 = math.max(0.0, math.min(xOf(sg.i.toDouble()), w - 110));
        if (x0 < w) {
          final st = sg.curStop.isNaN ? sg.sl : sg.curStop;
          final yE = yOf(sg.entry), yS = yOf(st), yT = yOf(sg.tp2);
          canvas.drawRect(
            Rect.fromLTRB(x0, math.min(yE, yS), w, math.max(yE, yS)),
            Paint()..color = _down.withOpacity(0.13),
          );
          canvas.drawRect(
            Rect.fromLTRB(x0, math.min(yE, yT), w, math.max(yE, yT)),
            Paint()..color = _up.withOpacity(0.11),
          );
        }
      }
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        sigs,
        pends,
        groups.first.$1,
        AppColors.gold,
        sources: srcs,
        pendingSrc: pSrcs,
        tagPer: names,
        pendTagPer: pNames,
      );
    }
    if (L.star && starr != null) {
      final r = starr!.res;
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        r.signals,
        r.pending,
        'نجوم',
        AppColors.gold,
        sources: r.sources,
        pendingSrc: r.pendingSrc,
        tagPer: [
          for (final sg in r.signals)
            _starTag(starr!, sg.i, sg.dir, (mr?.extra.contains(sg.i) ?? false)),
        ],
        pendTagPer: [
          for (final p in r.pending)
            '${_starTag(starr!, p.i, p.dir, false)} نجوم ${starr!.of(p.i, p.dir)}'
                .trim(),
        ],
        starsPer: [for (final sg in r.signals) starr!.of(sg.i, sg.dir)],
      );
    }
    // أحدث صفقة مفتوحة عبر الطبقات المشغّلة: الصفقات المفتوحة العكسية الأقدم «انعكست» ولا تُرسم خطوطها
    _newestDir = 0;
    var newestI = -1;
    for (final (on, l) in <(bool, List<PastSignal>?)>[
      (L.king, kingr?.res.signals),
      (L.mtf, mtfr?.signals),
      (L.fast, fastr?.signals),
      (L.vote, voter?.signals),
      (L.aiak, akr?.signals),
      (L.star, starr?.res.signals),
      (L.pq, pqr?.signals),
      (L.km, kmr?.signals),
      (L.dm, dmr?.signals),
      (L.st, str?.res.signals),
      (L.sm, smr?.signals),
      (L.mp, mr?.signals),
      (L.all, ar?.signals),
      (L.zero, zr?.signals),
      (L.alka, ak?.signals),
      (L.fz, fzr?.res.signals),
    ]) {
      if (!on) continue;
      for (final x in l ?? const <PastSignal>[]) {
        if (x.exitI < 0 && x.i > newestI) {
          newestI = x.i;
          _newestDir = x.dir;
        }
      }
    }
    // إشارة واحدة لكل (شمعة، اتجاه): ما يرسمه King لا يُعاد في MTF والإجماع و Fast و AK (لا علامات فوق بعض)
    final shown = <(int, int)>{};
    (List<PastSignal>, List<int>) fresh(
      List<PastSignal> sg,
      int Function(int q) stars,
    ) {
      final out = <PastSignal>[], st = <int>[];
      for (var q = 0; q < sg.length; q++) {
        final k = (sg[q].i, sg[q].dir);
        if (shown.contains(k)) continue;
        out.add(sg[q]);
        st.add(stars(q));
      }
      for (final x in out) {
        shown.add((x.i, x.dir));
      }
      return (out, st);
    }

    // ── King: إشارات أعلى 30% ثقة مع نجوم القوة (⭐ 30% • ⭐⭐ 15% • ⭐⭐⭐ 7%)
    if (L.king && kingr != null) {
      final r = kingr!.res;
      for (final x in r.signals) {
        shown.add((x.i, x.dir));
      }
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        r.signals,
        r.pending,
        'King',
        AppColors.gold,
        tagPer: List.filled(r.signals.length, 'King'),
        starsPer: [
          for (final sg in r.signals) math.max(1, kingr!.stars(sg.i, sg.dir)),
        ],
        pendTagPer: [
          for (final p in r.pending)
            'King ${'⭐' * math.max(1, kingr!.stars(p.i, p.dir))}',
        ],
      );
    }
    // ── PQ: نفس إشارات النجوم و SM و Alka مجتمعة في مؤشر واحد (أخضر شراء، أحمر بيع)
    if (L.pq && pqr != null) {
      final r = pqr!;
      final smKeys = {
        for (final x in smr?.signals ?? const <PastSignal>[]) (x.i, x.dir),
      };
      final stK = starr == null
          ? const <(int, int)>{}
          : starr!.stars.keys.toSet();
      bool inStars(PastSignal sg) => stK.contains((sg.i, sg.dir));
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        r.signals,
        r.pending,
        'PQ',
        null,
        tagPer: [
          for (final sg in r.signals)
            'PQ${starr != null && inStars(sg) ? ' ${_starTag(starr!, sg.i, sg.dir, false)}' : ''}${smKeys.contains((sg.i, sg.dir)) ? ' SM' : ''}'
                .trim(),
        ],
        pendTagPer: [for (final _ in r.pending) 'PQ'],
        starsPer: starr == null
            ? null
            : [
                for (final sg in r.signals)
                  inStars(sg) ? starr!.of(sg.i, sg.dir) : -1,
              ],
      );
    }
    // ── King متعدد الفريمات: «شراء» أو «بيع» فقط
    if (L.mtf && mtfr != null) {
      final r = mtfr!;
      final (sg, stars) = fresh(r.signals, (q) => mtfStarsOf(r, q));
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        sg,
        const [],
        '',
        null,
        tagPer: List.filled(sg.length, ''),
        starsPer: stars,
      );
    }
    // ── الإجماع: «شراء» أو «بيع» مع نجوم (5 / 6 / 7 مؤشرات متفقة)
    if (L.vote && voter != null) {
      final r = voter!;
      final (sg, stars) = fresh(r.signals, (q) => voteStarsOf(r, q));
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        sg,
        const [],
        '',
        null,
        tagPer: List.filled(sg.length, ''),
        starsPer: stars,
      );
    }
    // ── FZ: مناطق الفيبوناتشي — خضراء بعد موجة صاعدة، حمراء بعد موجة هابطة، وخط متقطع عند 0.786
    if (L.fz && fzr != null) {
      final f = fzr!;
      for (final z in f.zones) {
        if (z.to < i0 || z.from > i1) continue;
        final col = z.dir > 0 ? _up : _down;
        final x1 = math.max(0.0, xOf(z.from.toDouble()) - barW / 2);
        final x2 = math.min(w, xOf(z.to.toDouble()) + barW / 2);
        if (x2 <= x1) continue;
        final top = math.max(z.z5, z.z618), bot = math.min(z.z5, z.z618);
        final y1 = yOf(top), y2 = yOf(bot);
        final r = Rect.fromLTRB(x1, y1, x2, math.max(y2, y1 + 2));
        canvas.drawRect(r, Paint()..color = col.withOpacity(0.18));
        canvas.drawRect(
          r,
          Paint()
            ..color = col.withOpacity(0.75)
            ..style = PaintingStyle.stroke,
        );
        final y7 = yOf(z.z786);
        for (var x = x1; x < x2; x += 6) {
          canvas.drawLine(
            Offset(x, y7),
            Offset(math.min(x + 3, x2), y7),
            Paint()
              ..color = col.withOpacity(0.6)
              ..strokeWidth = 1,
          );
        }
      }
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        f.res.signals,
        const [],
        '',
        null,
        tagPer: List.filled(f.res.signals.length, ''),
      );
    }
    // ── Fast: «شراء» أو «بيع» فقط (النجوم للإشارات الأقوى)
    if (L.fast && fastr != null) {
      final r = fastr!;
      final (sg, stars) = fresh(r.signals, (q) => mtfStarsOf(r, q));
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        sg,
        const [],
        '',
        null,
        tagPer: List.filled(sg.length, ''),
        starsPer: stars,
      );
    }
    // ── AK: علامات شراء (أخضر) وبيع (أحمر) — توصيات AAB في أعلى 15% حسب King
    if (L.aiak && akr != null) {
      final r = akr!;
      final (sg, _) = fresh(r.signals, (q) => 0);
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        sg,
        r.pending,
        'AK',
        null,
        tagPer: [for (final _ in sg) 'AK'],
        pendTagPer: [for (final _ in r.pending) 'AK'],
      );
    }
    // ── Q (مبسّط): صندوق «السعر غالباً سيكون هنا» بخطين: أعلى متوقع وأدنى متوقع
    if (L.q && qr != null && qr!.i < n) {
      final q = qr!;
      final x0 = xOf((n - 1).toDouble()) + barW * 0.6;
      final xe = math.min(w - 4, x0 + math.max(barW * qH, 60));
      final top = q.band(3, qH), bot = q.band(1, qH);
      final yT = yOf(top), yB = yOf(bot);
      final gold = AppColors.gold;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      final box = RRect.fromRectAndRadius(
        Rect.fromLTRB(x0, yT, xe, yB),
        const Radius.circular(6),
      );
      canvas.drawRRect(box, Paint()..color = gold.withOpacity(0.12));
      final lp = Paint()
        ..color = gold
        ..strokeWidth = 1.4;
      _dashed(canvas, x0, xe, yT, lp, dash: 5, gap: 3);
      _dashed(canvas, x0, xe, yB, lp, dash: 5, gap: 3);
      // سهم الاتجاه في وسط الصندوق (فقط إذا الميل واضح)
      if (q.leanUp || q.leanDown) {
        final up = q.leanUp;
        final cx = (x0 + xe) / 2,
            cy = (yT + yB) / 2,
            s0 = math.min(10.0, (yB - yT) / 4);
        final path = Path()
          ..moveTo(cx, cy + (up ? -s0 : s0))
          ..lineTo(cx - s0, cy + (up ? s0 : -s0) * 0.6)
          ..lineTo(cx + s0, cy + (up ? s0 : -s0) * 0.6)
          ..close();
        canvas.drawPath(
          path,
          Paint()..color = (up ? _up : _down).withOpacity(0.85),
        );
      }
      canvas.restore();
      // أسهم Q السابقة على الشموع مع ✓ (صح) أو ✗ (خطأ)
      for (final ar in q.arrows) {
        if (ar.i < i0 || ar.i > i1) continue;
        final x = xOf(ar.i.toDouble());
        final up = ar.dir > 0;
        final y = up ? yOf(c[ar.i].low) + 10 : yOf(c[ar.i].high) - 10;
        final s0 = math.max(4.0, math.min(7.0, barW * 0.45));
        final col = up ? _up : _down;
        final tri = Path()
          ..moveTo(x, up ? y : y)
          ..lineTo(x - s0, up ? y + s0 * 1.4 : y - s0 * 1.4)
          ..lineTo(x + s0, up ? y + s0 * 1.4 : y - s0 * 1.4)
          ..close();
        canvas.drawPath(tri, Paint()..color = col.withOpacity(0.9));
        if (ar.result != 0) {
          final ok = ar.result > 0;
          final cy = up ? y + s0 * 1.4 + 8 : y - s0 * 1.4 - 8;
          final pen = Paint()
            ..color = ok ? _up : _down
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke;
          canvas.drawCircle(
            Offset(x, cy),
            6.5,
            Paint()..color = AppColors.bg.withOpacity(0.85),
          );
          if (ok) {
            canvas.drawPath(
              Path()
                ..moveTo(x - 3.5, cy)
                ..lineTo(x - 1, cy + 3)
                ..lineTo(x + 4, cy - 3),
              pen,
            );
          } else {
            canvas.drawLine(Offset(x - 3, cy - 3), Offset(x + 3, cy + 3), pen);
            canvas.drawLine(Offset(x + 3, cy - 3), Offset(x - 3, cy + 3), pen);
          }
        }
      }
      if (inY(top))
        _txt(
          canvas,
          'أعلى متوقع ${sym.fmt(top)}',
          Offset(math.max(4, xe - 118), yT - 15),
          color: gold,
          size: 9,
          bold: true,
        );
      if (inY(bot))
        _txt(
          canvas,
          'أدنى متوقع ${sym.fmt(bot)}',
          Offset(math.max(4, xe - 118), yB + 3),
          color: gold,
          size: 9,
          bold: true,
        );
    }
    // ── LT بعيد المدى: يُرسم على الفريم اليومي فقط
    if (L.lt && ltr != null && tf == '1d') {
      final r = ltr!;
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        r.signals,
        r.pending,
        'LT',
        const Color(0xFF4FC3F7),
        sources: r.sources,
        tagPer: [for (final x in r.sources) 'LT $x'],
      );
    }
    if (L.zero && zr != null) {
      _paintTagged(
        canvas,
        w,
        barW,
        xOf,
        yOf,
        inY,
        i0,
        i1,
        zr!.signals,
        zr!.pending,
        '0.1',
        null,
        upCol: zeroUp,
        downCol: zeroDown,
        darkText: true,
      );
    }

    // ── trade box (Entry / SL / TP1-3) like the QNA style
    if (f == null && s != null && s!.direction != Direction.neutral) {
      final x0 = math.max(0.0, xOf((n - 1).toDouble()) - barW / 2);
      if (x0 < w) {
        final yE = yOf(s!.entry), yS = yOf(s!.stopLoss), yT = yOf(s!.tp3);
        canvas.drawRect(
          Rect.fromLTRB(x0, math.min(yE, yT), w, math.max(yE, yT)),
          Paint()..color = _up.withOpacity(0.14),
        );
        canvas.drawRect(
          Rect.fromLTRB(x0, math.min(yE, yS), w, math.max(yE, yS)),
          Paint()..color = _down.withOpacity(0.16),
        );
        void tag(String name, double p, Color col) {
          if (!inY(p)) return;
          final y = yOf(p);
          canvas.drawLine(
            Offset(x0, y),
            Offset(w, y),
            Paint()
              ..color = col
              ..strokeWidth = 1.3,
          );
          _txt(
            canvas,
            '$name ${sym.fmt(p)}',
            Offset(w - 92, y - 12),
            color: Colors.white,
            size: 9,
            bg: col.withOpacity(0.85),
          );
        }

        tag('ENTRY', s!.entry, const Color(0xFF9AA5B8));
        tag('SL', s!.stopLoss, _down);
        tag('TP1', s!.tp1, _up);
        tag('TP2', s!.tp2, _up);
        tag('TP3', s!.tp3, _up);
      }
    }

    // ── المايسترو: ممر بصري متحرك مبني من نفس EMA8/EMA34/ATR14 في Flow Core v8.
    // هذا تغيير عرض فقط؛ لا يغيّر buildAlmaestro أو شروط الإشارة أو تثبيت الصفقة.
    final maestroSignal = L.maestro ? buildAlmaestro(c) : null;
    if (maestroSignal != null && maestroSignal.direction != Direction.neutral) {
      final closes = c.map((x) => x.close).toList();
      final visualFast = ema(closes, 8);
      final visualSlow = ema(closes, 34);
      final visualAtr = atr(c, 14);
      final upper = Path(), lower = Path();
      var started = false;
      for (var i = math.max(0, i0); i <= i1; i++) {
        final a = visualAtr[i];
        if (!a.isFinite || a <= 0 || visualFast[i].isNaN || visualSlow[i].isNaN)
          continue;
        // نفس مكونات Flow Core v8 المستخدمة في buildAlmaestro، للعرض فقط.
        final range = (c[i].high - c[i].low).abs();
        final candlePressure = range <= 0
            ? 0.0
            : ((c[i].close - c[i].open) / range).clamp(-1.0, 1.0);
        final trend = ((visualFast[i] - visualSlow[i]) / a).clamp(-1.0, 1.0);
        var pressure = 0.0;
        final from = math.max(1, i - 9).toInt();
        for (var k = from; k <= i; k++) {
          final r = (c[k].high - c[k].low).abs();
          if (r > 0)
            pressure += ((c[k].close - c[k].open) / r).clamp(-1.0, 1.0);
        }
        pressure = (pressure / (i - from + 1)).clamp(-1.0, 1.0);
        final score = (0.5 * pressure + 0.35 * trend + 0.15 * candlePressure)
            .clamp(-1.0, 1.0)
            .toDouble();
        // قوة المعادلة توسع الممر، واتجاهها يميل الخطين دون إضافة خط ثالث.
        final confidence = score.abs();
        final gap = a * (0.24 + confidence * 0.22);
        final bias = score * a * 0.10;
        final redPrice = visualFast[i] + gap - bias;
        final greenPrice = visualFast[i] - gap - bias;
        final x = xOf(i.toDouble());
        final redPoint = Offset(x, yOf(redPrice));
        final greenPoint = Offset(x, yOf(greenPrice));
        if (!started) {
          upper.moveTo(redPoint.dx, redPoint.dy);
          lower.moveTo(greenPoint.dx, greenPoint.dy);
          started = true;
        } else {
          upper.lineTo(redPoint.dx, redPoint.dy);
          lower.lineTo(greenPoint.dx, greenPoint.dy);
        }
      }
      if (started) {
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
        canvas.drawPath(
          upper,
          Paint()
            ..color = const Color(0xFFED607F)
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke,
        );
        canvas.drawPath(
          lower,
          Paint()
            ..color = const Color(0xFF20D6A0)
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke,
        );
        canvas.restore();
      }
      final buy = maestroSignal.direction == Direction.buy;
      final main = buy ? const Color(0xFF20D6A0) : const Color(0xFFED607F);
      final side = buy ? 'BUY' : 'SELL';
      // قيمة البطاقة هي Flow لحظة فتح الخطة المثبتة، لا قراءة الشمعة الحالية؛
      // حتى لا تظهر SELL مع FLOW موجب أو BUY مع FLOW سالب.
      final planFlow = maestroSignal.score.round();
      // موضع البطاقة هو شمعة إنشاء الخطة نفسها، وليس آخر شمعة.
      final signalIndex = _idxOf(
        maestroSignal.time.millisecondsSinceEpoch ~/ 1000,
      );
      if (signalIndex >= i0 && signalIndex <= i1) {
        final signalX = xOf(signalIndex.toDouble());
        final badgeX = (signalX - 56).clamp(8.0, w - 132.0).toDouble();
        final candleY = buy
            ? yOf(c[signalIndex].low) + 8
            : yOf(c[signalIndex].high) - 24;
        final badgeY = candleY.clamp(4.0, h - 24.0).toDouble();
        _txt(
          canvas,
          '${buy ? 'BUY — شراء' : 'SELL — بيع'}  PLAN ${planFlow >= 0 ? '+' : ''}$planFlow',
          Offset(badgeX, badgeY),
          color: Colors.white,
          size: 10,
          bold: true,
          bg: main.withOpacity(0.88),
        );
      }

      // مستويات الخطة ثابتة عند آخر إشارة، بينما الخطان والممر يتحركان بصرياً.
      final lastX = xOf((n - 1).toDouble());
      final planX = math.max(0.0, lastX - barW * 18);
      void planLevel(
        String name,
        double price,
        Color color, {
        bool dashed = true,
      }) {
        if (!price.isFinite || !inY(price)) return;
        final y = yOf(price);
        final pen = Paint()
          ..color = color.withOpacity(0.82)
          ..strokeWidth = 1.05;
        if (dashed) {
          _dashed(canvas, planX, w, y, pen, dash: 4, gap: 5);
        } else {
          canvas.drawLine(Offset(planX, y), Offset(w, y), pen);
        }
        _txt(
          canvas,
          '$name ${sym.fmt(price)}',
          Offset(w - 104, y - 11),
          color: Colors.white,
          size: 8.5,
          bg: color.withOpacity(0.78),
        );
      }

      planLevel(
        '$side ENTRY',
        maestroSignal.entry,
        const Color(0xFFD6DCE4),
        dashed: false,
      );
      planLevel('$side SL', maestroSignal.stopLoss, _down);
      planLevel('$side TP1', maestroSignal.tp1, const Color(0xFF54D8FF));
      planLevel('$side TP2', maestroSignal.tp2, const Color(0xFFB78CFF));
      planLevel('$side TP3', maestroSignal.tp3, const Color(0xFFF0CF65));
    }

    if (L.aor && aorSignalsOnChart.isNotEmpty) {
      final visibleAor = aorSignalsOnChart
          .where((signal) => signal.index >= i0 && signal.index <= i1)
          .toList();
      final latest = latestVisibleAor;
      if (latest != null) {
        final color = latest.isBuy ? _up : _down;
        final zoneLeft = math.max(
          0.0,
          xOf(latest.zoneIndex.toDouble()) - barW / 2,
        );
        final zoneRight = math.min(w, xOf(latest.index.toDouble()) + barW / 2);
        final zoneTop = yOf(latest.zoneTop);
        final zoneBottom = yOf(latest.zoneBottom);
        final zoneRect = Rect.fromLTRB(
          zoneLeft,
          math.min(zoneTop, zoneBottom),
          zoneRight,
          math.max(zoneTop, zoneBottom),
        );
        canvas.drawRect(
          zoneRect,
          Paint()..color = color.withValues(alpha: 0.10),
        );
        canvas.drawRect(
          zoneRect,
          Paint()
            ..color = color.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
        _txt(
          canvas,
          'منطقة OB',
          Offset(math.max(2, zoneLeft + 3), math.max(2, zoneRect.top - 13)),
          color: color,
          size: 8,
          bold: true,
          bg: AppColors.bg.withValues(alpha: 0.8),
          rtl: true,
        );

        final levelStart = math.max(0.0, xOf(latest.index.toDouble()));
        void level(
          double price,
          String label,
          Color lineColor, {
          bool dashed = true,
        }) {
          if (!inY(price) || levelStart >= w) return;
          final y = yOf(price);
          final pen = Paint()
            ..color = lineColor.withValues(alpha: 0.9)
            ..strokeWidth = label == 'دخول' ? 1.4 : 1.1;
          if (dashed) {
            _dashed(canvas, levelStart, w, y, pen, dash: 5, gap: 3);
          } else {
            canvas.drawLine(Offset(levelStart, y), Offset(w, y), pen);
          }
          _txt(
            canvas,
            'AOR $label',
            Offset(math.max(levelStart + 2, w - 92), y - 12),
            color: Colors.white,
            size: 8.5,
            bold: true,
            bg: lineColor.withValues(alpha: 0.88),
            rtl: true,
          );
          _axis.add((y, sym.fmt(price), 'AOR $label', lineColor));
        }

        level(latest.entry, 'دخول', const Color(0xFFD8DEE9), dashed: false);
        level(latest.stopLoss, 'وقف', _down);
        level(latest.takeProfit, 'هدف 2R', _up);
      }

      final firstMarker = visibleAor.length > 6 ? visibleAor.length - 6 : 0;
      for (final signal in visibleAor.skip(firstMarker)) {
        final candle = c[signal.index];
        final buy = signal.isBuy;
        final color = buy ? _up : _down;
        final x = xOf(signal.index.toDouble());
        final anchorY = (buy ? yOf(candle.low) + 6 : yOf(candle.high) - 6)
            .clamp(10.0, h - 10)
            .toDouble();
        final marker = Path();
        if (buy) {
          marker
            ..moveTo(x, anchorY - 6)
            ..lineTo(x - 6, anchorY + 5)
            ..lineTo(x + 6, anchorY + 5)
            ..close();
        } else {
          marker
            ..moveTo(x, anchorY + 6)
            ..lineTo(x - 6, anchorY - 5)
            ..lineTo(x + 6, anchorY - 5)
            ..close();
        }
        canvas.drawPath(marker, Paint()..color = color);
        final labelY = (buy ? anchorY + 8 : anchorY - 20)
            .clamp(1.0, h - 15)
            .toDouble();
        _txt(
          canvas,
          buy ? 'AOR شراء' : 'AOR بيع',
          Offset((x - 24).clamp(1.0, w - 48).toDouble(), labelY),
          color: Colors.white,
          size: 8,
          bold: true,
          bg: color,
          rtl: true,
        );
      }
    }

    if (L.am && amSignalsOnChart.isNotEmpty) {
      final visibleAm = amSignalsOnChart
          .where((signal) => signal.index >= i0 && signal.index <= i1)
          .toList();
      final latest = latestVisibleAm;
      if (latest != null) {
        final color = latest.isBuy ? _up : _down;
        final left = math.max(
          0.0,
          xOf(latest.rangeIndex.toDouble()) - barW / 2,
        );
        final right = math.min(w, xOf(latest.index.toDouble()) + barW / 2);
        final top = yOf(latest.demandTop);
        final bottom = yOf(latest.demandBottom);
        final rect = Rect.fromLTRB(
          left,
          math.min(top, bottom),
          right,
          math.max(top, bottom),
        );
        canvas.drawRect(rect, Paint()..color = color.withValues(alpha: 0.16));
        canvas.drawRect(
          rect,
          Paint()
            ..color = color.withValues(alpha: 0.8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
        final latestX = xOf(latest.index.toDouble());
        canvas.drawLine(
          Offset(latestX, 0),
          Offset(latestX, h),
          Paint()
            ..color = color.withValues(alpha: 0.28)
            ..strokeWidth = 1.0,
        );

        void amLevel(
          double price,
          String label,
          Color lineColor, {
          bool dashed = true,
        }) {
          if (!inY(price)) return;
          final y = yOf(price);
          final pen = Paint()
            ..color = lineColor.withValues(alpha: 0.95)
            ..strokeWidth = label == 'دخول' ? 1.8 : 1.3;
          if (dashed) {
            _dashed(
              canvas,
              math.max(0.0, xOf(latest.index.toDouble())),
              w,
              y,
              pen,
              dash: 5,
              gap: 3,
            );
          } else {
            canvas.drawLine(
              Offset(math.max(0.0, xOf(latest.index.toDouble())), y),
              Offset(w, y),
              pen,
            );
          }
          _txt(
            canvas,
            'AM $label',
            Offset(math.max(2.0, w - 105), y - 14),
            color: Colors.white,
            size: 9.5,
            bold: true,
            bg: lineColor.withValues(alpha: 0.95),
            rtl: true,
          );
          _axis.add((y, sym.fmt(price), 'AM $label', lineColor));
        }

        amLevel(latest.entry, 'دخول', const Color(0xFFD8DEE9), dashed: false);
        amLevel(latest.stopLoss, 'وقف', _down);
        amLevel(latest.takeProfit, 'هدف 1R', _up);
      }
      final first = visibleAm.length > 6 ? visibleAm.length - 6 : 0;
      for (final signal in visibleAm.skip(first)) {
        final candle = c[signal.index];
        final color = signal.isBuy ? _up : _down;
        final x = xOf(signal.index.toDouble());
        final y = (signal.isBuy ? yOf(candle.low) + 9 : yOf(candle.high) - 9)
            .clamp(14.0, h - 14)
            .toDouble();
        canvas.drawCircle(
          Offset(x, y),
          9,
          Paint()..color = color.withValues(alpha: 0.22),
        );
        final p = Path();
        if (signal.isBuy) {
          p
            ..moveTo(x, y - 9)
            ..lineTo(x - 8, y + 7)
            ..lineTo(x + 8, y + 7)
            ..close();
        } else {
          p
            ..moveTo(x, y + 9)
            ..lineTo(x - 8, y - 7)
            ..lineTo(x + 8, y - 7)
            ..close();
        }
        canvas.drawPath(
          p,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );
        final label = signal.isBuy ? 'AM BUY • شراء' : 'AM SELL • بيع';
        final labelY = (signal.isBuy ? y + 12 : y - 27)
            .clamp(1.0, h - 20)
            .toDouble();
        _txt(
          canvas,
          label,
          Offset((x - 46).clamp(1.0, w - 92).toDouble(), labelY),
          color: Colors.white,
          size: signal == latest ? 10.5 : 9,
          bold: true,
          bg: color.withValues(alpha: 0.96),
          rtl: true,
        );
        if (signal == latest) {
          _txt(
            canvas,
            'AM • ${signal.isBuy ? 'BUY' : 'SELL'} • 1R',
            Offset(
              (x - 48).clamp(1.0, w - 96).toDouble(),
              (signal.isBuy ? labelY + 18 : labelY - 18)
                  .clamp(1.0, h - 18)
                  .toDouble(),
            ),
            color: Colors.white,
            size: 9,
            bold: true,
            bg: const Color(0xFF111827).withValues(alpha: 0.95),
            rtl: false,
          );
        }
      }
    }

    // TP: بنية السوق ومنطقة العرض/الطلب وإشارة الاتجاه ومستويات الصفقة.
    if (L.tp) {
      if (tpDuration == null) {
        _txt(
          canvas,
          'TP يدعم 30m و1h و4h واليومي',
          const Offset(12, 28),
          color: const Color(0xFFFFC857),
          size: 10,
          bold: true,
          bg: const Color(0xFF111827).withValues(alpha: 0.92),
          rtl: true,
        );
      } else if (latestVisibleTp != null) {
        final trade = latestVisibleTp!;
        final color = trade.isBuy ? _up : _down;
        final zoneColor = trade.isBuy
            ? const Color(0xFF00C853)
            : const Color(0xFFFF5252);
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
        final x1 = (xOf(trade.bosI.toDouble()) - barW / 2)
            .clamp(0.0, w)
            .toDouble();
        final x2 = (xOf(trade.signalI.toDouble()) + barW / 2)
            .clamp(0.0, w)
            .toDouble();
        if (x2 > x1) {
          final top = yOf(trade.zoneTop).clamp(0.0, h).toDouble();
          final bottom = yOf(trade.zoneBottom).clamp(0.0, h).toDouble();
          final zoneRect = Rect.fromLTRB(x1, top, x2, bottom);
          canvas.drawRect(
            zoneRect,
            Paint()..color = zoneColor.withValues(alpha: 0.14),
          );
          final bodyTop = yOf(trade.bodyTop).clamp(0.0, h).toDouble();
          final bodyBottom = yOf(trade.bodyBottom).clamp(0.0, h).toDouble();
          canvas.drawRect(
            Rect.fromLTRB(x1, bodyTop, x2, bodyBottom),
            Paint()..color = zoneColor.withValues(alpha: 0.28),
          );
          _txt(
            canvas,
            trade.isBuy ? 'TP • طلب' : 'TP • عرض',
            Offset(math.max(2.0, x1 + 3), math.max(2.0, top + 3)),
            color: Colors.white,
            size: 9,
            bold: true,
            bg: zoneColor,
            rtl: true,
          );
        }
        if (trade.swingHighI >= i0 && trade.swingHighI <= i1) {
          final x = xOf(trade.swingHighI.toDouble());
          final y = yOf(c[trade.swingHighI].high);
          canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = color);
          _txt(
            canvas,
            trade.isBuy ? 'HH' : 'LH',
            Offset(math.max(1.0, x - 12), math.max(1.0, y - 20)),
            color: color,
            size: 9,
            bold: true,
          );
        }
        if (trade.swingLowI >= i0 && trade.swingLowI <= i1) {
          final x = xOf(trade.swingLowI.toDouble());
          final y = yOf(c[trade.swingLowI].low);
          canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = color);
          _txt(
            canvas,
            trade.isBuy ? 'HL' : 'LL',
            Offset(math.max(1.0, x - 12), y + 5),
            color: color,
            size: 9,
            bold: true,
          );
        }
        if (inY(trade.bosLevel)) {
          final y = yOf(trade.bosLevel);
          _dashed(
            canvas,
            xOf(trade.bosI.toDouble()).clamp(0.0, w).toDouble(),
            xOf(trade.signalI.toDouble()).clamp(0.0, w).toDouble(),
            y,
            Paint()
              ..color = color
              ..strokeWidth = 1.4,
          );
          _txt(
            canvas,
            'BOS',
            Offset(math.max(2.0, x1), y - 16),
            color: color,
            size: 9,
            bold: true,
          );
        }
        if (trade.signalI >= i0 && trade.signalI <= i1) {
          final x = xOf(trade.signalI.toDouble());
          final y = trade.isBuy
              ? yOf(c[trade.signalI].low) + 12
              : yOf(c[trade.signalI].high) - 12;
          canvas.drawCircle(
            Offset(x, y),
            9,
            Paint()..color = color.withValues(alpha: 0.25),
          );
          _txt(
            canvas,
            trade.isBuy ? 'TP شراء' : 'TP بيع',
            Offset(math.max(1.0, x - 34), y - 22),
            color: Colors.white,
            size: 9,
            bold: true,
            bg: color,
            rtl: true,
          );
        }
        final startX = xOf(trade.entryI.toDouble()).clamp(0.0, w).toDouble();
        final endX = trade.exitI < 0
            ? w
            : xOf(math.min(trade.exitI, i1).toDouble())
                  .clamp(0.0, w)
                  .toDouble();
        void tpLevel(
          double price,
          String label,
          Color levelColor, {
          bool dashed = false,
        }) {
          if (!inY(price)) return;
          final y = yOf(price);
          final paint = Paint()
            ..color = levelColor
            ..strokeWidth = 1.3;
          if (dashed) {
            _dashed(canvas, startX, endX, y, paint);
          } else {
            canvas.drawLine(Offset(startX, y), Offset(endX, y), paint);
          }
          _txt(
            canvas,
            'TP $label ${sym.fmt(price)}',
            Offset(math.max(2.0, w - 135), y - 14),
            color: Colors.white,
            size: 9,
            bold: true,
            bg: levelColor,
            rtl: true,
          );
          _axis.add((y, sym.fmt(price), 'TP $label', levelColor));
        }

        tpLevel(trade.entry, 'دخول', const Color(0xFF42A5F5));
        tpLevel(trade.stop, 'وقف', const Color(0xFFFF5252), dashed: true);
        tpLevel(trade.target4R, '4R', const Color(0xFF00C853));
        canvas.restore();
      }
    }

    // EPRO — خط المتوسط المتكيف فقط.
    if (L.epro && eproResult != null) {
      final result = eproResult;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      final path = Path();
      var open = false;
      for (
        var i = math.max(i0, eproInitPeriod - 1).toInt();
        i <= i1 && i < result.average.length;
        i++
      ) {
        final value = result.average[i];
        if (!value.isFinite) {
          open = false;
          continue;
        }
        final point = Offset(xOf(i.toDouble()), yOf(value));
        if (open) {
          path.lineTo(point.dx, point.dy);
        } else {
          path.moveTo(point.dx, point.dy);
          open = true;
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF58D5FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

      canvas.restore();
    }

    // FR — خط واحد أخضر في النظام الصاعد وأحمر في الهابط (مع هامش ارتداد مضاد للتذبذب).
    if (L.fr && frResult != null && eproResult != null) {
      final xValues = frResult.average;
      final eValues = eproResult.average;
      final frRegime = buildFrRegime(c, epro: eproResult, fr: frResult);
      final abovePath = Path();
      final belowPath = Path();
      int? priorI;
      double priorX = 0, priorE = 0;
      var aboveOpen = false, belowOpen = false;
      for (
        var i = math.max(i0, eproInitPeriod - 1).toInt();
        i <= i1 && i < xValues.length && i < eValues.length;
        i++
      ) {
        final xValue = xValues[i], eValue = eValues[i];
        if (!xValue.isFinite || !eValue.isFinite) {
          priorI = null;
          aboveOpen = false;
          belowOpen = false;
          continue;
        }
        final nowAbove = frRegime[i] > 0 || (frRegime[i] == 0 && xValue >= eValue);
        if (priorI == null) {
          if (nowAbove) {
            abovePath.moveTo(xOf(i.toDouble()), yOf(xValue));
            aboveOpen = true;
          } else {
            belowPath.moveTo(xOf(i.toDouble()), yOf(xValue));
            belowOpen = true;
          }
        } else {
          final prevAbove =
              frRegime[priorI] > 0 || (frRegime[priorI] == 0 && priorX >= priorE);
          final px = xOf(priorI.toDouble()), py = yOf(priorX);
          final cx = xOf(i.toDouble()), cy = yOf(xValue);
          if (prevAbove == nowAbove) {
            if (nowAbove) {
              if (!aboveOpen) abovePath.moveTo(px, py);
              abovePath.lineTo(cx, cy);
              aboveOpen = true;
              belowOpen = false;
            } else {
              if (!belowOpen) belowPath.moveTo(px, py);
              belowPath.lineTo(cx, cy);
              belowOpen = true;
              aboveOpen = false;
            }
          } else {
            final prevGap = priorX - priorE;
            final gap = xValue - eValue;
            final denom = prevGap - gap;
            final fraction = denom.abs() > 1e-12
                ? (prevGap / denom).clamp(0.0, 1.0)
                : 0.5;
            final crossX = px + (cx - px) * fraction;
            final crossY = py + (cy - py) * fraction;
            if (prevAbove) {
              if (!aboveOpen) abovePath.moveTo(px, py);
              abovePath.lineTo(crossX, crossY);
              belowPath.moveTo(crossX, crossY);
              belowPath.lineTo(cx, cy);
              aboveOpen = false;
              belowOpen = true;
            } else {
              if (!belowOpen) belowPath.moveTo(px, py);
              belowPath.lineTo(crossX, crossY);
              abovePath.moveTo(crossX, crossY);
              abovePath.lineTo(cx, cy);
              belowOpen = false;
              aboveOpen = true;
            }
          }
        }
        priorI = i;
        priorX = xValue;
        priorE = eValue;
      }
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      paint.color = _up;
      canvas.drawPath(abovePath, paint);
      paint.color = _down;
      canvas.drawPath(belowPath, paint);
      canvas.restore();
    }

    // WE: خط متحرك متصل يتغير لونه بين الصعود والهبوط مع انتقال لوني ناعم عند الانعكاس.
    if (L.we && weResult != null && weResult.line.isNotEmpty) {
      final values = weResult.line;
      final scores = weResult.score;
      final bullish = weResult.bullish;
      final signals = weResult.signals;
      final haloPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 5.0;
      final corePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.3;
      final dotPaint = Paint()..style = PaintingStyle.fill;

      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

      for (
        var i = math.max(i0 + 1, 1).toInt();
        i <= i1 && i < values.length && i < bullish.length;
        i++
      ) {
        if (!values[i - 1].isFinite || !values[i].isFinite) continue;
        final p0 = Offset(xOf((i - 1).toDouble()), yOf(values[i - 1]));
        final p1 = Offset(xOf(i.toDouble()), yOf(values[i]));
        final prevCol = bullish[i - 1] ? _up : _down;
        final col = bullish[i] ? _up : _down;
        final rawScore = i < scores.length && scores[i].isFinite
            ? scores[i]
            : 0.0;
        final normScore = (rawScore.abs() / 65.0).clamp(0.0, 1.0).toDouble();
        final strokeW = 2.0 + 0.65 * normScore;

        if (bullish[i] != bullish[i - 1] && (p1 - p0).distanceSquared > 1e-6) {
          final grad = LinearGradient(
            colors: [prevCol, col],
          ).createShader(Rect.fromPoints(p0, p1));
          haloPaint
            ..shader = LinearGradient(
              colors: [
                prevCol.withValues(alpha: 0.14),
                col.withValues(alpha: 0.14),
              ],
            ).createShader(Rect.fromPoints(p0, p1))
            ..strokeWidth = strokeW + 2.8;
          corePaint
            ..shader = grad
            ..strokeWidth = strokeW;
        } else {
          haloPaint
            ..shader = null
            ..color = col.withValues(alpha: 0.14)
            ..strokeWidth = strokeW + 2.8;
          corePaint
            ..shader = null
            ..color = col
            ..strokeWidth = strokeW;
        }

        canvas.drawLine(p0, p1, haloPaint);
        canvas.drawLine(p0, p1, corePaint);
      }

      haloPaint.shader = null;
      corePaint.shader = null;

      final lastIdx = values.length - 1;
      final lastWe = values.last;
      final lastVisible = i1 >= lastIdx;
      if (lastVisible && lastWe.isFinite && inY(lastWe)) {
        final endCol = bullish.last ? _up : _down;
        final endX = xOf(lastIdx.toDouble());
        final endY = yOf(lastWe);
        dotPaint.color = endCol.withValues(alpha: 0.24);
        canvas.drawCircle(Offset(endX, endY), 6.0, dotPaint);
        dotPaint.color = endCol;
        canvas.drawCircle(Offset(endX, endY), 3.2, dotPaint);
      }

      // إشارات WE: سهم أخضر للدخول، وأحمر للخروج أسفل/أعلى الشمعة.
      for (
        var i = math.max(i0, 0).toInt();
        i <= i1 && i < signals.length && i < c.length;
        i++
      ) {
        final signal = signals[i];
        if (signal == 0) continue;
        final isBuy = signal > 0;
        final x = xOf(i.toDouble());
        final anchorPrice = isBuy ? c[i].low : c[i].high;
        if (!anchorPrice.isFinite) continue;
        final y = yOf(anchorPrice) + (isBuy ? 14.0 : -14.0);
        final color = isBuy ? _up : _down;
        dotPaint.color = color.withValues(alpha: 0.24);
        canvas.drawCircle(Offset(x, y), 11.5, dotPaint);
        dotPaint.color = color;
        final arrow = Path();
        if (isBuy) {
          arrow
            ..moveTo(x, y - 6.5)
            ..lineTo(x - 6.5, y + 5.0)
            ..lineTo(x + 6.5, y + 5.0);
        } else {
          arrow
            ..moveTo(x, y + 6.5)
            ..lineTo(x - 6.5, y - 5.0)
            ..lineTo(x + 6.5, y - 5.0);
        }
        arrow.close();
        canvas.drawPath(arrow, dotPaint);
        _txt(
          canvas,
          isBuy ? 'BUY' : 'EXIT',
          Offset(x + 8.0, y - 5.0),
          color: color,
          size: 8.0,
          bold: true,
        );
      }
      canvas.restore();

      if (lastVisible && lastWe.isFinite && inY(lastWe)) {
        final lastScore = scores.last.isFinite ? scores.last.round() : 0;
        final signStr = lastScore >= 0 ? '+$lastScore' : '$lastScore';
        _txt(
          canvas,
          'WE $signStr',
          Offset(math.max(2.0, w - 54), yOf(lastWe) - 14),
          color: bullish.last ? _up : _down,
          size: 9.5,
          bold: true,
        );
      }
    }

    // SS: إشارات بيع وشراء نظيفة بأسهم متوهجة بدون خطوط أو زحمة (Clean 2).
    if (L.ss && ssResult != null && ssResult.signals.isNotEmpty) {
      final signals = ssResult.signals;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      final glowPaint = Paint()..style = PaintingStyle.fill;
      final arrowPaint = Paint()..style = PaintingStyle.fill;

      for (
        var i = math.max(i0, 0).toInt();
        i <= i1 && i < signals.length && i < c.length;
        i++
      ) {
        final s = signals[i];
        if (s == 0) continue;
        final isBuy = s > 0;
        final x = xOf(i.toDouble());
        final anchorPrice = isBuy ? c[i].low : c[i].high;
        if (!anchorPrice.isFinite) continue;
        final y = yOf(anchorPrice) + (isBuy ? 14.0 : -14.0);
        final col = isBuy ? _up : _down;

        glowPaint.color = col.withValues(alpha: 0.24);
        canvas.drawCircle(Offset(x, y), 11.5, glowPaint);

        arrowPaint.color = col;
        final arrow = Path();
        if (isBuy) {
          arrow.moveTo(x, y - 6.5);
          arrow.lineTo(x - 6.5, y + 5.0);
          arrow.lineTo(x + 6.5, y + 5.0);
        } else {
          arrow.moveTo(x, y + 6.5);
          arrow.lineTo(x - 6.5, y - 5.0);
          arrow.lineTo(x + 6.5, y - 5.0);
        }
        arrow.close();
        canvas.drawPath(arrow, arrowPaint);
      }
      canvas.restore();
    }

    // NX: شريط موجي نقي بدون توهج مع بوابات ألماس على الانعطافات وعلامات BUY/SELL نظيفة.
    if (L.nx && nxResult != null && nxResult.line.isNotEmpty) {
      final values = nxResult.line;
      final trend = nxResult.trend;
      final energy = nxResult.energy;
      final signals = nxResult.signals;

      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

      final ribbonPaint = Paint()..style = PaintingStyle.fill;
      final railPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..strokeCap = StrokeCap.round;
      final corePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final fillPaint = Paint()..style = PaintingStyle.fill;
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;

      // 1) شريط اتجاهي شفاف يتبع الموجة + خط أساسي نقي متناسب السمك مع الطاقة
      for (
        var i = math.max(i0 + 1, 1).toInt();
        i <= i1 && i < values.length && i < trend.length;
        i++
      ) {
        if (!values[i - 1].isFinite || !values[i].isFinite) continue;
        final x0 = xOf((i - 1).toDouble());
        final y0 = yOf(values[i - 1]);
        final x1 = xOf(i.toDouble());
        final y1 = yOf(values[i]);
        final isUp = trend[i] >= 0;
        final col = isUp ? _up : _down;
        final e0 = (i - 1) < energy.length ? energy[i - 1] : 0.5;
        final e1 = i < energy.length ? energy[i] : 0.5;

        if (trend[i] == trend[i - 1]) {
          final dir = isUp ? 1.0 : -1.0;
          final off0 = dir * (5.0 + 9.0 * e0);
          final off1 = dir * (5.0 + 9.0 * e1);
          final quad = Path()
            ..moveTo(x0, y0)
            ..lineTo(x1, y1)
            ..lineTo(x1, y1 + off1)
            ..lineTo(x0, y0 + off0)
            ..close();
          ribbonPaint.color = col.withValues(alpha: 0.08 + 0.05 * e1);
          canvas.drawPath(quad, ribbonPaint);

          railPaint.color = col.withValues(alpha: 0.28);
          canvas.drawLine(Offset(x0, y0 + off0), Offset(x1, y1 + off1), railPaint);
        }

        corePaint
          ..color = col
          ..strokeWidth = 1.9 + 0.9 * e1;
        canvas.drawLine(Offset(x0, y0), Offset(x1, y1), corePaint);
      }

      // 2) بوابة ألماس نظيفة على الموجة + علامة ▲ BUY / ▼ SELL خفيفة قرب الشمعة
      for (
        var i = math.max(i0, 0).toInt();
        i <= i1 && i < signals.length && i < values.length && i < c.length;
        i++
      ) {
        final s = signals[i];
        if (s == 0 || !values[i].isFinite) continue;
        final isBuy = s > 0;
        final col = isBuy ? _up : _down;
        final x = xOf(i.toDouble());
        final yl = yOf(values[i]);

        // معيّن ألماسي حاد مباشرة على الخط
        const r = 4.6;
        final diamond = Path()
          ..moveTo(x, yl - r)
          ..lineTo(x + r, yl)
          ..lineTo(x, yl + r)
          ..lineTo(x - r, yl)
          ..close();
        fillPaint.color = Colors.white;
        canvas.drawPath(diamond, fillPaint);
        borderPaint.color = col;
        canvas.drawPath(diamond, borderPaint);

        // علامة نصية نظيفة بدون صندوق داكن أو خط ربط مزعج
        final candleAnchor = isBuy ? c[i].low : c[i].high;
        final refY = candleAnchor.isFinite
            ? (isBuy
                  ? math.max(yl + 10.0, yOf(candleAnchor) + 12.0)
                  : math.min(yl - 10.0, yOf(candleAnchor) - 12.0))
            : (yl + (isBuy ? 14.0 : -14.0));
        final labelY = refY.clamp(12.0, math.max(12.0, h - 12.0)).toDouble();

        final label = isBuy ? '▲ BUY' : '▼ SELL';
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontFamily: chartFont,
              color: col,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final textX = (x - tp.width / 2)
            .clamp(2.0, math.max(2.0, w - tp.width - 2.0))
            .toDouble();
        tp.paint(canvas, Offset(textX, labelY - tp.height / 2));
      }

      // 3) نقطة النهاية الحية على آخر شمعة
      final lastNx = values.last;
      if (lastNx.isFinite && inY(lastNx)) {
        final endCol = trend.last >= 0 ? _up : _down;
        final endX = xOf((values.length - 1).toDouble());
        final endY = yOf(lastNx);
        fillPaint.color = endCol;
        canvas.drawCircle(Offset(endX, endY), 3.2, fillPaint);
      }

      canvas.restore();

      if (lastNx.isFinite && inY(lastNx)) {
        final isUp = trend.last >= 0;
        _txt(
          canvas,
          isUp ? 'NX ▲' : 'NX ▼',
          Offset(math.max(2.0, w - 42), yOf(lastNx) - 14),
          color: isUp ? _up : _down,
          size: 9.5,
          bold: true,
        );
      }
    }

    // W: خطان متحركان (أخضر سريع وأحمر بطيء) من HH وFR وEPRO مع علامات التقاطع.
    if (L.w && wResult != null && wResult.fastLine.isNotEmpty) {
      final fast = wResult.fastLine;
      final slow = wResult.slowLine;
      final signals = wResult.signals;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

      final cloudPaint = Paint()..style = PaintingStyle.fill;
      final slowPaint = Paint()
        ..color = _down.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.0;
      final fastPaint = Paint()
        ..color = _up
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.6;
      final dotFill = Paint()..style = PaintingStyle.fill;
      final dotRing = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;

      for (
        var i = math.max(i0 + 1, 1).toInt();
        i <= i1 && i < fast.length && i < slow.length;
        i++
      ) {
        if (!fast[i - 1].isFinite ||
            !fast[i].isFinite ||
            !slow[i - 1].isFinite ||
            !slow[i].isFinite) {
          continue;
        }
        final x0 = xOf((i - 1).toDouble());
        final x1 = xOf(i.toDouble());
        final f0 = Offset(x0, yOf(fast[i - 1]));
        final f1 = Offset(x1, yOf(fast[i]));
        final s0 = Offset(x0, yOf(slow[i - 1]));
        final s1 = Offset(x1, yOf(slow[i]));

        cloudPaint.color = (fast[i] >= slow[i] ? _up : _down).withValues(alpha: 0.11);
        final poly = Path()
          ..moveTo(f0.dx, f0.dy)
          ..lineTo(f1.dx, f1.dy)
          ..lineTo(s1.dx, s1.dy)
          ..lineTo(s0.dx, s0.dy)
          ..close();
        canvas.drawPath(poly, cloudPaint);
        canvas.drawLine(s0, s1, slowPaint);
        canvas.drawLine(f0, f1, fastPaint);
      }

      for (
        var i = math.max(i0, 0).toInt();
        i <= i1 && i < signals.length && i < fast.length;
        i++
      ) {
        final sig = signals[i];
        if (sig == 0 || !fast[i].isFinite) continue;
        final center = Offset(xOf(i.toDouble()), yOf(fast[i]));
        dotFill.color = sig > 0 ? _up : _down;
        canvas.drawCircle(center, 4.5, dotFill);
        canvas.drawCircle(center, 4.5, dotRing);
      }

      canvas.restore();

      final lastFast = fast.last;
      if (lastFast.isFinite && inY(lastFast)) {
        _txt(
          canvas,
          'W',
          Offset(math.max(2.0, w - 30), yOf(lastFast) - 14),
          color: (slow.last.isFinite && lastFast >= slow.last) ? _up : _down,
          size: 9.5,
          bold: true,
        );
      }
    }

    // HX: خطان متحركان من HH وFR وEPRO (أخضر سريع وأحمر أساس) وإشارات تقاطع شراء/بيع.
    if (L.hx && hxResult != null && hxResult.redLine.isNotEmpty) {
      final redValues = hxResult.redLine;
      final greenValues = hxResult.greenLine;
      final hxSignals = hxResult.signals;

      final greenCore = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.1
        ..color = _up;
      final redCore = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.1
        ..color = _down;

      final greenPath = Path();
      final redPath = Path();
      var greenOpen = false;
      var redOpen = false;
      for (var j = math.max(0, i0).toInt();
          j <= i1 && j < redValues.length && j < greenValues.length;
          j++) {
        final gv = greenValues[j];
        if (gv.isFinite) {
          final pt = Offset(xOf(j.toDouble()), yOf(gv));
          if (greenOpen) {
            greenPath.lineTo(pt.dx, pt.dy);
          } else {
            greenPath.moveTo(pt.dx, pt.dy);
            greenOpen = true;
          }
        } else {
          greenOpen = false;
        }

        final rv = redValues[j];
        if (rv.isFinite) {
          final pt = Offset(xOf(j.toDouble()), yOf(rv));
          if (redOpen) {
            redPath.lineTo(pt.dx, pt.dy);
          } else {
            redPath.moveTo(pt.dx, pt.dy);
            redOpen = true;
          }
        } else {
          redOpen = false;
        }
      }

      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      canvas.drawPath(redPath, redCore);
      canvas.drawPath(greenPath, greenCore);

      final sigFill = Paint()..style = PaintingStyle.fill;
      final ringStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;

      for (var j = math.max(0, i0).toInt();
          j <= i1 && j < hxSignals.length && j < c.length;
          j++) {
        final s = hxSignals[j];
        if (s == 0) continue;
        final isBuy = s > 0;
        final col = isBuy ? _up : _down;
        final cx = xOf(j.toDouble());

        if (j < greenValues.length && greenValues[j].isFinite) {
          final cy = yOf(greenValues[j]);
          sigFill.color = Colors.white;
          canvas.drawCircle(Offset(cx, cy), 3.4, sigFill);
          ringStroke.color = col;
          canvas.drawCircle(Offset(cx, cy), 3.4, ringStroke);
        }

        final anchorPrice = isBuy ? c[j].low : c[j].high;
        if (!anchorPrice.isFinite) continue;
        final py = yOf(anchorPrice) + (isBuy ? 14.0 : -14.0);

        sigFill.color = col;
        final arrow = Path();
        if (isBuy) {
          arrow
            ..moveTo(cx, py - 5.8)
            ..lineTo(cx - 5.2, py + 4.0)
            ..lineTo(cx + 5.2, py + 4.0)
            ..close();
        } else {
          arrow
            ..moveTo(cx, py + 5.8)
            ..lineTo(cx - 5.2, py - 4.0)
            ..lineTo(cx + 5.2, py - 4.0)
            ..close();
        }
        canvas.drawPath(arrow, sigFill);
      }
      canvas.restore();

      final lastGreen = greenValues.last;
      if (lastGreen.isFinite && inY(lastGreen)) {
        _txt(
          canvas,
          'HX',
          Offset(math.max(2.0, w - 34), yOf(lastGreen) - 14),
          color: (redValues.last.isFinite && lastGreen >= redValues.last)
              ? _up
              : _down,
          size: 9.5,
          bold: true,
        );
      }
    }

    // IS: خطان متحركان (أخضر سريع + أحمر مرجعي) من HH وFR وEPRO.
    // تقاطع الأخضر فوق الأحمر = صعود، وتحت الأحمر = هبوط.
    if (L.isLine && isResult != null && isResult.green.isNotEmpty) {
      final gVals = isResult.green;
      final rVals = isResult.red;
      final sigs = isResult.signal;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));

      final ribbonPaint = Paint()..style = PaintingStyle.fill;
      final greenPath = Path();
      final redPath = Path();
      var gOpen = false;
      var rOpen = false;

      final startIdx = math.max(i0, 0).toInt();
      final endIdx = math.min(i1, math.min(gVals.length, rVals.length) - 1);

      for (var i = startIdx; i <= endIdx; i++) {
        final gv = gVals[i];
        final rv = rVals[i];
        final x = xOf(i.toDouble());

        if (i > startIdx &&
            gVals[i - 1].isFinite &&
            rVals[i - 1].isFinite &&
            gv.isFinite &&
            rv.isFinite) {
          final x0 = xOf((i - 1).toDouble());
          final quad = Path()
            ..moveTo(x0, yOf(gVals[i - 1]))
            ..lineTo(x, yOf(gv))
            ..lineTo(x, yOf(rv))
            ..lineTo(x0, yOf(rVals[i - 1]))
            ..close();
          ribbonPaint.color = (gv >= rv ? _up : _down).withValues(alpha: 0.12);
          canvas.drawPath(quad, ribbonPaint);
        }

        if (gv.isFinite) {
          final y = yOf(gv);
          if (!gOpen) {
            greenPath.moveTo(x, y);
            gOpen = true;
          } else {
            greenPath.lineTo(x, y);
          }
        } else {
          gOpen = false;
        }

        if (rv.isFinite) {
          final y = yOf(rv);
          if (!rOpen) {
            redPath.moveTo(x, y);
            rOpen = true;
          } else {
            redPath.lineTo(x, y);
          }
        } else {
          rOpen = false;
        }
      }

      canvas.drawPath(
        redPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.2
          ..color = _down,
      );
      canvas.drawPath(
        greenPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.3
          ..color = _up,
      );

      final triPaint = Paint()..style = PaintingStyle.fill;
      for (var i = startIdx; i <= endIdx && i < sigs.length; i++) {
        final s = sigs[i];
        if (s == 0 || !gVals[i].isFinite) continue;
        final x = xOf(i.toDouble());
        if (s == 1) {
          final y = yOf(c[i].low) + 10;
          triPaint.color = _up;
          final tri = Path()
            ..moveTo(x, y - 5)
            ..lineTo(x + 5, y + 4)
            ..lineTo(x - 5, y + 4)
            ..close();
          canvas.drawPath(tri, triPaint);
        } else if (s == -1) {
          final y = yOf(c[i].high) - 10;
          triPaint.color = _down;
          final tri = Path()
            ..moveTo(x, y + 5)
            ..lineTo(x + 5, y - 4)
            ..lineTo(x - 5, y - 4)
            ..close();
          canvas.drawPath(tri, triPaint);
        }
      }
      canvas.restore();

      var lastIdx = gVals.length - 1;
      while (lastIdx >= 0 && !gVals[lastIdx].isFinite) {
        lastIdx--;
      }
      if (lastIdx >= 0 && inY(gVals[lastIdx])) {
        _txt(
          canvas,
          'IS',
          Offset(math.max(2.0, w - 34), yOf(gVals[lastIdx]) - 14),
          color: gVals[lastIdx] >= rVals[lastIdx] ? _up : _down,
          size: 9.5,
          bold: true,
        );
      }
    }

    // HH — خط مركب واحد: الوسيط بين Zero-Lag v4 وVolatility v2 وPredictive v2.
    if (L.hh && c.length >= 60) {
      final values = hhSeries(c);
      final path = Path();
      var open = false;
      for (var j = math.max(0, i0).toInt(); j <= i1 && j < values.length; j++) {
        final value = values[j];
        if (!value.isFinite) {
          open = false;
          continue;
        }
        final point = Offset(xOf(j.toDouble()), yOf(value));
        if (open) {
          path.lineTo(point.dx, point.dy);
        } else {
          path.moveTo(point.dx, point.dy);
          open = true;
        }
      }
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFFFC857)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      canvas.restore();

      final lastHh = values.last;
      if (lastHh.isFinite && inY(lastHh)) {
        _txt(
          canvas,
          'HH',
          Offset(math.max(2.0, w - 34), yOf(lastHh) - 14),
          color: const Color(0xFFFFC857),
          size: 9.5,
          bold: true,
          bg: const Color(0xFF111827).withOpacity(0.9),
        );
      }
    }

    // ── خط آخر سعر
    final last = c.last.close;
    final lastCol = c.last.close >= c.last.open ? _up : _down;
    if (inY(last)) {
      _dashed(
        canvas,
        0,
        w,
        yOf(last),
        Paint()
          ..color = lastCol.withOpacity(0.75)
          ..strokeWidth = 1,
        dash: 3,
        gap: 3,
      );
    }
    canvas.restore();

    // ── اللوحة السفلية (RSI / MACD)
    if (subH > 0)
      _paintSub(canvas, Rect.fromLTWH(0, h, w, subH), xOf, barW, i0, i1);

    // ── سعر آخر شمعة + العد التنازلي لإغلاقها
    final ly = yOf(last).clamp(0.0, h - 26).toDouble();
    _pill(canvas, sym.fmt(last), Offset(w + 1, ly - 7), lastCol, bold: true);
    final mins = _tfMin[tf];
    if (mins != null) {
      final secs = mins * 60;
      final nowS = now.millisecondsSinceEpoch ~/ 1000;
      var left = (c.last.ts + secs) - nowS;
      if (left < 0 || left > secs) left = secs - (nowS % secs);
      final hh = left ~/ 3600, mm = (left % 3600) ~/ 60, ss = left % 60;
      final t = hh > 0
          ? '$hh:${mm.toString().padLeft(2, '0')}:${ss.toString().padLeft(2, '0')}'
          : '${mm.toString().padLeft(2, '0')}:${ss.toString().padLeft(2, '0')}';
      _pill(canvas, t, Offset(w + 1, ly + 8), lastCol.withOpacity(0.55));
    }

    _paintAxisTags(canvas, w, h, ly);

    // ── رأس الشارت: OHLC للشمعة الحالية أو التي تحت المؤشر
    int? cIdx;
    double? cx, cy;
    if (cross != null) {
      cIdx = ((cross!.dx.clamp(0.0, w)) / barW + leftIdx - 0.5)
          .round()
          .clamp(i0, i1)
          .toInt();
      cx = xOf(cIdx.toDouble()); // التصاق بمنتصف الشمعة
      cy = cross!.dy.clamp(0.0, fullH).toDouble();
    }
    _header(canvas, cIdx ?? n - 1, w);
    if (f != null) _legend(canvas, w);

    // ── المؤشر المتقاطع
    if (cIdx != null) {
      final cp = Paint()
        ..color = Colors.white54
        ..strokeWidth = 0.8;
      _dashed(canvas, 0, w, cy!, cp, dash: 3, gap: 3);
      var y = 0.0;
      while (y < fullH) {
        canvas.drawLine(Offset(cx!, y), Offset(cx, math.min(y + 3, fullH)), cp);
        y += 6;
      }
      if (cy <= h) {
        final price = hi - cy / h * (hi - lo);
        _pill(canvas, sym.fmt(price), Offset(w + 1, cy - 7), AppColors.accent);
        // نقطة التقاطع + بطاقة صغيرة: البعد عن السعر الحالي (%) وعدد الشموع من الآن
        canvas.drawCircle(
          Offset(cx!, cy),
          6,
          Paint()..color = AppColors.accent.withOpacity(0.22),
        );
        canvas.drawCircle(
          Offset(cx, cy),
          2.6,
          Paint()..color = AppColors.accent,
        );
        final last = c[n - 1].close;
        final pct = (price - last) / last * 100;
        final bars = n - 1 - cIdx;
        final txt =
            '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%${bars > 0 ? '  ·  $bars شمعة' : ''}';
        final tp = TextPainter(
          text: TextSpan(
            text: txt,
            style: TextStyle(
              fontFamily: chartFont,
              color: pct >= 0 ? AppColors.up : AppColors.down,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final bw = tp.width + 12, bh = tp.height + 6;
        var bx = cx + 10;
        if (bx + bw > w - 4) bx = cx - 10 - bw;
        var by = cy - bh - 10;
        if (by < 4) by = cy + 10;
        final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, bw, bh),
          const Radius.circular(6),
        );
        canvas.drawRRect(r, Paint()..color = AppColors.card.withOpacity(0.94));
        canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = AppColors.border,
        );
        tp.paint(canvas, Offset(bx + 6, by + 3));
      }
      final t = c[cIdx].time;
      _pill(
        canvas,
        '${_date(t)} ${_time(t)}',
        Offset(cx! - 34, fullH + 2),
        AppColors.accent,
      );
    }
  }

  void _pill(Canvas cv, String t, Offset o, Color bg, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontFamily: chartFont,
          color: bg.computeLuminance() > 0.35
              ? AppColors.onAccent
              : Colors.white,
          fontSize: 10,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    cv.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o.dx, o.dy - 1, tp.width + 8, tp.height + 2),
        const Radius.circular(3),
      ),
      Paint()..color = bg,
    );
    tp.paint(cv, Offset(o.dx + 4, o.dy));
  }

  String _date(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';

  String _vol(double v) {
    if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(2)}B';
    if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(2)}M';
    if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)}K';
    return v.toStringAsFixed(0);
  }

  void _header(Canvas cv, int i, double w) {
    final q = c[i];
    final prev = i > 0 ? c[i - 1].close : q.open;
    final ch = prev == 0 ? 0.0 : (q.close - prev) / prev * 100;
    final col = q.close >= q.open ? _up : _down;
    final spans = <TextSpan>[
      const TextSpan(
        text: 'O ',
        style: TextStyle(color: AppColors.muted),
      ),
      TextSpan(
        text: '${sym.fmt(q.open)}  ',
        style: TextStyle(color: col),
      ),
      const TextSpan(
        text: 'H ',
        style: TextStyle(color: AppColors.muted),
      ),
      TextSpan(
        text: '${sym.fmt(q.high)}  ',
        style: TextStyle(color: col),
      ),
      const TextSpan(
        text: 'L ',
        style: TextStyle(color: AppColors.muted),
      ),
      TextSpan(
        text: '${sym.fmt(q.low)}  ',
        style: TextStyle(color: col),
      ),
      const TextSpan(
        text: 'C ',
        style: TextStyle(color: AppColors.muted),
      ),
      TextSpan(
        text: '${sym.fmt(q.close)}  ',
        style: TextStyle(color: col),
      ),
      TextSpan(
        text: '${ch >= 0 ? '+' : ''}${ch.toStringAsFixed(2)}%',
        style: TextStyle(color: col, fontWeight: FontWeight.w700),
      ),
      if (q.volume > 0)
        TextSpan(
          text: '   Vol ${_vol(q.volume)}',
          style: const TextStyle(color: AppColors.muted),
        ),
    ];
    final tp = TextPainter(
      text: TextSpan(
        style: TextStyle(fontFamily: chartFont, fontSize: 10),
        children: spans,
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: w - 8);
    // شريط كامل بخلفية شبه معتمة حتى لا تغطيه العلامات
    cv.drawRect(
      Rect.fromLTWH(0, 0, w, tp.height + 7),
      Paint()..color = AppColors.bg.withOpacity(0.92),
    );
    tp.paint(cv, const Offset(6, 4));
  }

  List<Candle> _heikin() {
    final out = <Candle>[];
    var o = (c[0].open + c[0].close) / 2;
    var cl = (c[0].open + c[0].high + c[0].low + c[0].close) / 4;
    for (var i = 0; i < c.length; i++) {
      final q = c[i];
      if (i > 0) {
        o = (o + cl) / 2;
        cl = (q.open + q.high + q.low + q.close) / 4;
      }
      out.add(
        Candle(
          q.time,
          o,
          math.max(q.high, math.max(o, cl)),
          math.min(q.low, math.min(o, cl)),
          cl,
          q.volume,
        ),
      );
    }
    return out;
  }

  void _paintOrFlowBand(
    Canvas cv,
    OrFlowResult result,
    double Function(double) xOf,
    double Function(double) yOf,
    int i0,
    int i1,
    double w,
    double h,
  ) {
    cv.save();
    cv.clipRect(Rect.fromLTWH(0, 0, w, h));
    final buy = const Color(0xFF25E3AE);
    final sell = const Color(0xFFFF6982);
    final neutral = AppColors.muted.withOpacity(0.42);

    // OR Flow Ladder: كتل منفصلة بدل النهر أو الحزام المستمر.
    for (var i = i0; i < i1 && i + 1 < result.points.length; i++) {
      final point = result.points[i];
      if (!point.spine.isFinite ||
          !point.upper.isFinite ||
          !point.lower.isFinite)
        continue;
      final pressure = point.pressure.clamp(-1.0, 1.0).toDouble();
      final amount = pressure.abs();
      final levels = (amount * 4).ceil();
      if (levels == 0) continue;
      final isBuy = pressure >= 0;
      final color = isBuy ? buy : sell;
      final range =
          (isBuy ? point.upper - point.spine : point.spine - point.lower) / 4;
      final width = ((xOf((i + 1).toDouble()) - xOf(i.toDouble())) * 0.72)
          .clamp(3.0, 14.0)
          .toDouble();
      final left = xOf(i.toDouble()) - width / 2;
      for (var level = 0; level < levels; level++) {
        final inner = level * range;
        final outer = (level + 1) * range;
        final priceA = isBuy ? point.spine + inner : point.spine - inner;
        final priceB = isBuy ? point.spine + outer : point.spine - outer;
        final top = math.min(yOf(priceA), yOf(priceB));
        final bottom = math.max(yOf(priceA), yOf(priceB));
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTRB(left, top + 0.7, left + width, bottom - 0.7),
          const Radius.circular(1.6),
        );
        cv.drawRRect(
          rect,
          Paint()..color = color.withOpacity(0.28 + level * 0.13),
        );
      }
    }

    // محور توازن رفيع يربط السلم بالسعر دون إنشاء قناة مستمرة.
    for (var i = i0; i < i1 && i + 1 < result.points.length; i++) {
      final a = result.points[i], b = result.points[i + 1];
      if (!a.spine.isFinite || !b.spine.isFinite) continue;
      cv.drawLine(
        Offset(xOf(i.toDouble()), yOf(a.spine)),
        Offset(xOf((i + 1).toDouble()), yOf(b.spine)),
        Paint()
          ..color = neutral
          ..strokeWidth = 1.15,
      );
    }

    for (final signal in result.signals) {
      if (signal.i < i0 || signal.i > i1 || signal.i >= result.points.length)
        continue;
      final point = result.points[signal.i];
      if (!point.atr.isFinite) continue;
      final isBuy = signal.dir > 0;
      final color = isBuy ? buy : sell;
      final y = yOf(
        isBuy ? point.upper + point.atr * 0.20 : point.lower - point.atr * 0.20,
      );
      final x = xOf(signal.i.toDouble());
      final marker = Path();
      if (isBuy) {
        marker
          ..moveTo(x, y - 5)
          ..lineTo(x - 5, y + 3.5)
          ..lineTo(x + 5, y + 3.5)
          ..close();
      } else {
        marker
          ..moveTo(x, y + 5)
          ..lineTo(x - 5, y - 3.5)
          ..lineTo(x + 5, y - 3.5)
          ..close();
      }
      cv.drawPath(marker, Paint()..color = color);
      _txt(
        cv,
        isBuy ? 'BUY' : 'SELL',
        Offset(x + 5, y + (isBuy ? -15 : 5)),
        color: color,
        size: 7.5,
        bold: true,
        bg: AppColors.bg.withOpacity(0.72),
      );
    }

    final last = result.points[math.min(i1, result.points.length - 1)];
    if (last.pressure.isFinite) {
      final color = last.pressure >= 0 ? buy : sell;
      _txt(
        cv,
        last.pressure >= 0 ? 'BUY LADDER' : 'SELL LADDER',
        Offset(w - 82, 12),
        color: color,
        size: 8,
        bold: true,
        bg: AppColors.bg.withOpacity(0.72),
      );
    }
    cv.restore();
  }

  void _paintSub(
    Canvas cv,
    Rect r,
    double Function(double) xOf,
    double barW,
    int i0,
    int i1,
  ) {
    final cl = c.map((e) => e.close).toList();
    cv.save();
    cv.clipRect(r);
    final gp = Paint()
      ..color = AppColors.muted.withOpacity(0.35)
      ..strokeWidth = 1;
    Path line(List<double> v, double Function(double) y) {
      final p = Path();
      var open = false;
      for (var i = i0; i <= i1; i++) {
        if (v[i].isNaN) {
          open = false;
          continue;
        }
        final o = Offset(xOf(i.toDouble()), y(v[i]));
        if (open) {
          p.lineTo(o.dx, o.dy);
        } else {
          p.moveTo(o.dx, o.dy);
          open = true;
        }
      }
      return p;
    }

    Paint stroke(Color c, [double w = 1.4]) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    String label;
    if (L.sub == 'or_flow' && orFlow != null) {
      final result = orFlow!;
      double y(double value) =>
          r.center.dy - (r.height / 2 - 8) * value.clamp(-1.0, 1.0).toDouble();
      final zero = y(0);
      final buyThreshold = y(0.52);
      final sellThreshold = y(-0.52);
      cv.drawRect(
        Rect.fromLTRB(r.left, y(1), r.right, buyThreshold),
        Paint()..color = _up.withOpacity(0.075),
      );
      cv.drawRect(
        Rect.fromLTRB(r.left, buyThreshold, r.right, sellThreshold),
        Paint()..color = AppColors.muted.withOpacity(0.025),
      );
      cv.drawRect(
        Rect.fromLTRB(r.left, sellThreshold, r.right, y(-1)),
        Paint()..color = _down.withOpacity(0.075),
      );
      _dashed(cv, r.left, r.right, zero, gp, dash: 3, gap: 4);
      _dashed(
        cv,
        r.left,
        r.right,
        buyThreshold,
        Paint()..color = _up.withOpacity(0.45),
        dash: 5,
        gap: 5,
      );
      _dashed(
        cv,
        r.left,
        r.right,
        sellThreshold,
        Paint()..color = _down.withOpacity(0.45),
        dash: 5,
        gap: 5,
      );
      _txt(
        cv,
        'BUY PRESSURE',
        Offset(r.left + 5, r.top + 2),
        color: _up.withOpacity(0.95),
        size: 7.5,
        bold: true,
      );
      _txt(
        cv,
        'SELL PRESSURE',
        Offset(r.left + 5, r.bottom - 12),
        color: _down.withOpacity(0.95),
        size: 7.5,
        bold: true,
      );
      _txt(
        cv,
        'NEUTRAL',
        Offset(r.left + 5, zero - 5),
        color: AppColors.muted.withOpacity(0.75),
        size: 6.5,
        bold: true,
      );
      final pressure = [for (final point in result.points) point.pressure];
      final lastPressure = i1 < pressure.length ? pressure[i1] : double.nan;
      final columnWidth = (barW * 0.66).clamp(2.0, 12.0).toDouble();
      for (var i = i0; i <= i1 && i < pressure.length; i++) {
        if (!pressure[i].isFinite) continue;
        final value = pressure[i].clamp(-1.0, 1.0).toDouble();
        final top = math.min(zero, y(value));
        final bottom = math.max(zero, y(value));
        final color = value >= 0 ? _up : _down;
        final column = RRect.fromRectAndRadius(
          Rect.fromLTRB(
            xOf(i.toDouble()) - columnWidth / 2,
            top,
            xOf(i.toDouble()) + columnWidth / 2,
            bottom,
          ),
          const Radius.circular(1.5),
        );
        cv.drawRRect(
          column,
          Paint()..color = color.withOpacity(0.28 + value.abs() * 0.34),
        );
      }
      final stateColor = lastPressure.isFinite && lastPressure >= 0
          ? _up
          : _down;
      final stateText = lastPressure.isFinite && lastPressure >= 0
          ? 'BUY  ${lastPressure.toStringAsFixed(2)}'
          : 'SELL ${lastPressure.isFinite ? lastPressure.toStringAsFixed(2) : '-'}';
      _txt(
        cv,
        stateText,
        Offset(r.right - 62, r.top + 2),
        color: stateColor,
        size: 7.5,
        bold: true,
        bg: AppColors.bg.withOpacity(0.72),
      );
      for (final signal in result.signals) {
        if (signal.i < i0 ||
            signal.i > i1 ||
            signal.i >= pressure.length ||
            !pressure[signal.i].isFinite)
          continue;
        final buy = signal.dir > 0;
        final color = buy ? _up : _down;
        final curvePoint = Offset(
          xOf(signal.i.toDouble()),
          y(pressure[signal.i]),
        );
        // حسب القراءة البصرية المطلوبة: BUY أسفل المنحنى وSELL أعلاه.
        final signalY = (curvePoint.dy + (buy ? 13 : -13))
            .clamp(r.top + 6, r.bottom - 6)
            .toDouble();
        final point = Offset(curvePoint.dx, signalY);
        final marker = Path();
        if (buy) {
          marker
            ..moveTo(point.dx, point.dy - 4.5)
            ..lineTo(point.dx - 4.5, point.dy + 4)
            ..lineTo(point.dx + 4.5, point.dy + 4)
            ..close();
        } else {
          marker
            ..moveTo(point.dx, point.dy + 4.5)
            ..lineTo(point.dx - 4.5, point.dy - 4)
            ..lineTo(point.dx + 4.5, point.dy - 4)
            ..close();
        }
        cv.drawPath(marker, Paint()..color = color);
        final textY = (buy ? point.dy + 5 : point.dy - 14)
            .clamp(r.top + 1, r.bottom - 10)
            .toDouble();
        _txt(
          cv,
          buy ? 'BUY' : 'SELL',
          Offset(point.dx + 4, textY),
          color: color,
          size: 7.5,
          bold: true,
        );
      }
      label =
          'OR Flow pressure  ${lastPressure.isFinite ? lastPressure.toStringAsFixed(2) : '-'}';
      cv.restore();
    } else if (L.sub == 'rsi') {
      final fast = rsiValues(c, period: 7);
      double y(double x) => r.top + 4 + (r.height - 8) * (100 - x) / 100;
      cv.drawRect(
        Rect.fromLTRB(r.left, y(100), r.right, y(60)),
        Paint()..color = _down.withOpacity(0.045),
      );
      cv.drawRect(
        Rect.fromLTRB(r.left, y(40), r.right, y(0)),
        Paint()..color = _up.withOpacity(0.045),
      );
      _dashed(cv, r.left, r.right, y(50), gp, dash: 3, gap: 4);
      const fastColor = Color(0xFF4DD0E1);
      cv.drawPath(line(fast, y), stroke(fastColor, 1.7));
      final fastLast = fast[i1];
      label =
          'RSI سريع Cutler (7): ${fastLast.isFinite ? fastLast.toStringAsFixed(1) : '-'}';
      for (final mark in rsim ?? const <ChartMark>[]) {
        final idx = _idxOf(mark.ts);
        if (idx < i0 || idx > i1 || c[idx].ts != mark.ts || !fast[idx].isFinite)
          continue;
        final isBuy = mark.bias > 0;
        final color = isBuy ? _up : _down;
        final point = Offset(xOf(idx.toDouble()), y(fast[idx]));
        final arrow = Path();
        if (isBuy) {
          arrow
            ..moveTo(point.dx, point.dy - 5)
            ..lineTo(point.dx - 4.5, point.dy + 3.5)
            ..lineTo(point.dx + 4.5, point.dy + 3.5)
            ..close();
        } else {
          arrow
            ..moveTo(point.dx, point.dy + 5)
            ..lineTo(point.dx - 4.5, point.dy - 3.5)
            ..lineTo(point.dx + 4.5, point.dy - 3.5)
            ..close();
        }
        cv.drawPath(arrow, Paint()..color = color);
        final grade = mark.text.startsWith('S')
            ? mark.text.substring(1)
            : mark.text;
        final tag = '${isBuy ? 'شراء' : 'بيع'} $grade';
        final tagY = (point.dy + (isBuy ? -15 : 5))
            .clamp(r.top + 2, r.bottom - 11)
            .toDouble();
        final tagX = point.dx > r.right - 50
            ? math.max(r.left + 2, point.dx - 48).toDouble()
            : point.dx + 4;
        _txt(
          cv,
          tag,
          Offset(tagX, tagY),
          color: color,
          size: 8,
          bold: true,
          rtl: true,
          bg: AppColors.bg.withOpacity(0.88),
        );
      }
      cv.restore();
      _txt(
        cv,
        'سريع 7',
        Offset(r.right + 4, r.top + 3),
        color: fastColor,
        size: 8.5,
        rtl: true,
      );
    } else {
      final fastMode = L.sub == 'macd_fast';
      final filtered = fastMode ? macdFastFiltered(c) : null;
      final m = filtered?.values ?? macd(cl);
      var mx = 0.0;
      for (var i = i0; i <= i1; i++) {
        for (final x in [m.line[i], m.signal[i], m.hist[i]]) {
          if (!x.isNaN) mx = math.max(mx, x.abs());
        }
      }
      if (mx == 0) mx = 1;
      double y(double x) => r.center.dy - (r.height / 2 - 6) * x / mx;
      cv.drawLine(Offset(r.left, y(0)), Offset(r.right, y(0)), gp);
      final bw = math.max(1.0, barW * 0.6);
      for (var i = i0; i <= i1; i++) {
        final hv = m.hist[i];
        if (hv.isNaN) continue;
        final grow =
            i > 0 && !m.hist[i - 1].isNaN && hv.abs() >= m.hist[i - 1].abs();
        final col = hv >= 0 ? _up : _down;
        final x = xOf(i.toDouble());
        cv.drawRect(
          Rect.fromLTRB(
            x - bw / 2,
            math.min(y(0), y(hv)),
            x + bw / 2,
            math.max(y(0), y(hv)),
          ),
          Paint()..color = col.withOpacity(grow ? 0.75 : 0.35),
        );
      }
      cv.drawPath(line(m.line, y), stroke(const Color(0xFF4FC3F7), 1.3));
      cv.drawPath(line(m.signal, y), stroke(const Color(0xFFFFB74D), 1.3));
      if (filtered != null) {
        // لا نرسم إشارة على آخر شمعة لأنها قد تكون ما زالت تتكوّن وتتغير لحظيًا.
        final signalEnd = math.min(i1, c.length - 2);
        for (var i = i0; i <= signalEnd; i++) {
          final direction = filtered.signals[i];
          if (direction == 0 || m.hist[i].isNaN) continue;
          final x = xOf(i.toDouble());
          final yMark = (y(m.hist[i]) + (direction > 0 ? -6 : 6))
              .clamp(r.top + 4, r.bottom - 4)
              .toDouble();
          final marker = Path();
          if (direction > 0) {
            marker
              ..moveTo(x, yMark - 4)
              ..lineTo(x - 3.5, yMark + 3)
              ..lineTo(x + 3.5, yMark + 3)
              ..close();
          } else {
            marker
              ..moveTo(x, yMark + 4)
              ..lineTo(x - 3.5, yMark - 3)
              ..lineTo(x + 3.5, yMark - 3)
              ..close();
          }
          cv.drawPath(marker, Paint()..color = direction > 0 ? _up : _down);
        }
      }
      final h = m.hist[i1];
      label = fastMode
          ? 'MACD سريع 8/21/5 • مفلتر  ${h.isNaN ? '-' : h.toStringAsPrecision(3)}'
          : 'MACD 12 26 9  ${h.isNaN ? '-' : h.toStringAsPrecision(3)}';
      cv.restore();
    }
    _txt(
      cv,
      label,
      Offset(r.left + 6, r.top + 3),
      color: AppColors.text,
      size: 10,
    );
  }

  void _paintForecast(
    Canvas cv,
    double w,
    double h,
    double barW,
    double Function(double) xOf,
    double Function(double) yOf,
    bool Function(double) inY,
    int i0,
    int i1,
  ) {
    final fc = f!;
    final n = c.length;

    // أنماط الشموع اليابانية على كل شمعة
    if (L.pats && barW >= 3) {
      var lastUp = -1e9, lastDn = -1e9; // منع تداخل الأسماء
      for (final p in fc.patterns) {
        if (p.i < i0 || p.i > i1) continue;
        final x = xOf(p.i.toDouble());
        if (p.bias > 0) {
          if (x - lastUp < 42) continue;
          lastUp = x;
        } else {
          if (x - lastDn < 42) continue;
          lastDn = x;
        }
        final col = (p.bias > 0 ? _up : _down).withOpacity(0.85);
        if (p.bias > 0) {
          _txt(
            cv,
            p.label,
            Offset(x - 12, yOf(c[p.i].low) + 24),
            color: col,
            size: 8,
            rtl: true,
          );
        } else {
          _txt(
            cv,
            p.label,
            Offset(x - 12, yOf(c[p.i].high) - 34),
            color: col,
            size: 8,
            rtl: true,
          );
        }
      }
    }

    // التوصيات على الشارت ونتيجتها الحقيقية
    if (L.sigs) {
      for (final sg in fc.signals) {
        final exitI = sg.exitI < 0 ? n - 1 : sg.exitI;
        if (exitI < i0 || sg.i > i1) continue;
        final buy = sg.dir > 0;
        final col = buy ? _up : _down;
        final xs = xOf(sg.i.toDouble()), xe = xOf(exitI.toDouble()) + barW / 2;
        // صندوق الصفقة: أخضر للهدف ، أحمر للوقف
        final yE = yOf(sg.entry), yS = yOf(sg.sl), yT = yOf(sg.tp2);
        cv.drawRect(
          Rect.fromLTRB(xs, math.min(yE, yT), xe, math.max(yE, yT)),
          Paint()..color = _up.withOpacity(0.08),
        );
        cv.drawRect(
          Rect.fromLTRB(xs, math.min(yE, yS), xe, math.max(yE, yS)),
          Paint()..color = _down.withOpacity(0.08),
        );
        cv.drawLine(
          Offset(xs, yE),
          Offset(xe, yE),
          Paint()
            ..color = Colors.white54
            ..strokeWidth = 1,
        );
        _dashed(
          cv,
          xs,
          xe,
          yOf(sg.tp1),
          Paint()
            ..color = _up.withOpacity(0.6)
            ..strokeWidth = 1,
          dash: 3,
          gap: 3,
        );
        // سهم كبير عند شمعة الإشارة
        final k = c[sg.i];
        final path = Path();
        if (buy) {
          final y = yOf(k.low) + 4;
          path
            ..moveTo(xs, y)
            ..lineTo(xs - 7, y + 12)
            ..lineTo(xs + 7, y + 12)
            ..close();
        } else {
          final y = yOf(k.high) - 4;
          path
            ..moveTo(xs, y)
            ..lineTo(xs - 7, y - 12)
            ..lineTo(xs + 7, y - 12)
            ..close();
        }
        cv.drawPath(
          path,
          Paint()..color = sg.strong ? col : col.withOpacity(0.6),
        );
        _txt(
          cv,
          buy ? 'شراء' : 'بيع',
          Offset(
            xs - 10,
            buy ? yOf(k.low) + 14 : math.max(40.0, yOf(k.high) - 28),
          ),
          color: Colors.white,
          size: 8,
          bold: true,
          bg: col,
          rtl: true,
        );
        if (sg.total > 0) {
          _txt(
            cv,
            '${sg.agree}/${sg.total}',
            Offset(xs - 8, buy ? yOf(k.low) + 28 : yOf(k.high) - 40),
            color: col,
            size: 8,
          );
        }
        // النتيجة
        if (sg.exitI >= 0 || sg.result != 0) {
          final rm = sg.rMultiple;
          final res = sg.result >= 1
              ? '${rm >= 0 ? '+' : ''}${rm.toStringAsFixed(1)}R'
              : sg.result == -2
              ? '⌛ انتهت المهلة'
              : 'SL';
          final rc = sg.result > 0
              ? _up
              : sg.result == -2
              ? AppColors.muted
              : _down;
          final ry = sg.result > 0 ? yOf(sg.result == 2 ? sg.tp2 : sg.tp1) : yS;
          _txt(
            cv,
            res,
            Offset(xe - 28, ry - 14),
            color: Colors.white,
            size: 9,
            bold: true,
            bg: rc,
            rtl: sg.result == -2,
          );
        } else {
          _txt(
            cv,
            'مفتوحة',
            Offset(xe - 34, yE - 14),
            color: AppColors.onAccent,
            size: 9,
            bg: AppColors.accent,
            rtl: true,
          );
        }
      }
    }

    // Edge Algo مستقل عن طبقة AAB Algo: يعرض أحدث صفقة ضمن مدى الشارت ومستوياتها.
    if (_elgoOn && eg!.signals.isNotEmpty) {
      AlgoSignal? latest;
      for (final candidate in eg!.signals) {
        if (candidate.i < 0 || candidate.i >= n || candidate.i > i1) continue;
        final end = candidate.exitI < 0 ? n - 1 : candidate.exitI;
        if (end >= i0) latest = candidate;
      }
      if (latest != null) {
        final trade = latest;
        final buy = trade.dir > 0;
        final col = buy ? _up : _down;
        final trailingStop = trade.result >= 2
            ? trade.tp1
            : trade.result == 1
            ? trade.entry
            : trade.sl;
        if (trade.i >= i0 && trade.i <= i1) {
          final x = xOf(trade.i.toDouble());
          final candle = c[trade.i];
          final y = buy ? yOf(candle.low) + 5 : yOf(candle.high) - 5;
          final arrow = Path();
          if (buy) {
            arrow
              ..moveTo(x, y)
              ..lineTo(x - 6, y + 10)
              ..lineTo(x + 6, y + 10)
              ..close();
          } else {
            arrow
              ..moveTo(x, y)
              ..lineTo(x - 6, y - 10)
              ..lineTo(x + 6, y - 10)
              ..close();
          }
          cv.drawPath(arrow, Paint()..color = col);
          _txt(
            cv,
            buy ? 'Edge شراء' : 'Edge بيع',
            Offset(x - 8, buy ? y + 11 : y - 24),
            color: Colors.white,
            size: 8,
            bold: true,
            bg: col,
            rtl: true,
          );
        }

        final endI = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        final startI = math.max(i0, math.min(trade.i + 1, i1));
        if (endI >= startI) {
          final xStart = xOf(startI.toDouble());
          final xEnd = math.min(
            w,
            math.max(xStart + 8, xOf(endI.toDouble()) + barW / 2),
          );
          void level(double price, String tag, Color color) {
            if (!price.isFinite || !inY(price)) return;
            final y = yOf(price);
            _dashed(
              cv,
              xStart,
              xEnd,
              y,
              Paint()
                ..color = color.withOpacity(0.82)
                ..strokeWidth = 1,
              dash: 4,
              gap: 3,
            );
            _txt(
              cv,
              'Edge $tag ${sym.fmt(price)}',
              Offset(xEnd - 3, y - 11),
              color: color,
              size: 8,
              bold: true,
              endAt: true,
            );
          }

          level(trade.entry, 'دخول', const Color(0xFFD8DEE9));
          level(trailingStop, 'وقف', _down);
          level(trade.tp1, 'TP1', _up);
          level(trade.tp2, 'TP2', _up);
          level(trade.tp3, 'TP3', _up);
        }
      }
    }

    // GF — الحسابات الفعلية للمؤشرات الثلاثة وإشارات BOS ومستويات 1R/2R/3R.
    if (L.gf && gf != null && gf!.epro.length == n) {
      void drawLine(List<double> values, Color color, double width) {
        final path = Path();
        var open = false;
        for (var i = i0; i <= i1 && i < values.length; i++) {
          final value = values[i];
          if (!value.isFinite) {
            open = false;
            continue;
          }
          final point = Offset(xOf(i.toDouble()), yOf(value));
          if (open) {
            path.lineTo(point.dx, point.dy);
          } else {
            path.moveTo(point.dx, point.dy);
            open = true;
          }
        }
        cv.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width,
        );
      }

      cv.save();
      cv.clipRect(Rect.fromLTWH(0, 0, w, h));
      drawLine(gf!.epro, const Color(0xFF58D5FF), 1.4);
      drawLine(gf!.hh, const Color(0xFFFFC857), 1.5);
      drawLine(gf!.fr, const Color(0xFFB388FF), 1.4);
      cv.restore();

      GfSignal? latest;
      final visibleSignals = gf!.signals
          .where((signal) => signal.i >= i0 && signal.i <= i1)
          .toList();
      final first = visibleSignals.length > 6 ? visibleSignals.length - 6 : 0;
      for (final signal in visibleSignals.skip(first)) {
        final buy = signal.dir > 0;
        final color = buy ? _up : _down;
        final candle = c[signal.i];
        final x = xOf(signal.i.toDouble());
        final anchor = Offset(x, yOf(buy ? candle.low : candle.high));
        _loBalloon(
          cv,
          buy ? 'GF شراء' : 'GF بيع',
          anchor,
          color,
          above: buy,
          maxW: w,
          maxH: h,
        );
      }
      for (final signal in gf!.signals) {
        if (signal.i <= i1 && signal.entryIndex >= i0) latest = signal;
      }
      if (latest != null && latest.entryIndex <= i1) {
        final trade = latest;
        final xStart = xOf(math.max(i0, trade.entryIndex).toDouble());
        final xEnd = math.min(w, xOf(i1.toDouble()) + barW / 2);
        void level(
          double price,
          String tag,
          Color lineColor, {
          double width = 1,
        }) {
          if (!price.isFinite || !inY(price)) return;
          final y = yOf(price);
          _dashed(
            cv,
            xStart,
            xEnd,
            y,
            Paint()
              ..color = lineColor.withValues(alpha: 0.9)
              ..strokeWidth = width,
            dash: 4,
            gap: 3,
          );
          _txt(
            cv,
            'GF $tag ${sym.fmt(price)}',
            Offset(xEnd - 3, y - 11),
            color: lineColor,
            size: 8,
            bold: true,
            endAt: true,
          );
        }

        level(trade.entry, 'دخول', const Color(0xFFD8DEE9), width: 1.2);
        level(trade.stop, 'وقف', _down, width: 1.5);
        level(trade.target1, 'TP1', AppColors.gold, width: 1.2);
        level(trade.target2, 'TP2', AppColors.gold);
        level(trade.target3, 'TP3', AppColors.gold);
      }
    }

    // D — EPRO average crossover markers and ATR trade levels.
    if (L.d && dr != null && dr!.eproAverage.length == n) {
      void drawEpro(List<double> values, Color color, double width) {
        final path = Path();
        var open = false;
        for (var i = i0; i <= i1 && i < values.length; i++) {
          final value = values[i];
          if (!value.isFinite) {
            open = false;
            continue;
          }
          final point = Offset(xOf(i.toDouble()), yOf(value));
          if (open) {
            path.lineTo(point.dx, point.dy);
          } else {
            path.moveTo(point.dx, point.dy);
            open = true;
          }
        }
        cv.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width,
        );
      }

      drawEpro(dr!.eproAverage, const Color(0xFF58D5FF), 2.0);

      DTrade? latest;
      for (final trade in dr!.trades) {
        final tradeEnd = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        if (trade.i > i1 || tradeEnd < i0) continue;
        latest = trade;
        if (trade.i < i0) continue;
        final buy = trade.dir > 0;
        final color = buy ? _up : _down;
        final crossI = trade.i;
        final priorGap = c[crossI - 1].close - dr!.eproAverage[crossI - 1];
        final currentGap = c[crossI].close - dr!.eproAverage[crossI];
        final fraction = (priorGap.abs() / (priorGap.abs() + currentGap.abs()))
            .clamp(0.0, 1.0)
            .toDouble();
        final x = xOf(crossI - 1 + fraction);
        final crossPrice =
            dr!.eproAverage[crossI - 1] +
            (dr!.eproAverage[crossI] - dr!.eproAverage[crossI - 1]) * fraction;
        final y = yOf(crossPrice);
        final marker = Offset(x, y);
        // Bright layered marker: soft glow, filled core, and a white rim.
        cv.drawCircle(
          marker,
          14,
          Paint()
            ..color = color.withValues(alpha: 0.12)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        cv.drawCircle(
          marker,
          10,
          Paint()
            ..color = color.withValues(alpha: 0.28)
            ..style = PaintingStyle.fill,
        );
        final triangle = Path();
        if (buy) {
          triangle
            ..moveTo(x, y - 9)
            ..lineTo(x - 8, y + 6)
            ..lineTo(x + 8, y + 6)
            ..close();
        } else {
          triangle
            ..moveTo(x, y + 9)
            ..lineTo(x - 8, y - 6)
            ..lineTo(x + 8, y - 6)
            ..close();
        }
        cv.drawPath(
          triangle,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );
        cv.drawPath(
          triangle,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
        _txt(
          cv,
          buy ? 'D BUY' : 'D SELL',
          Offset(x + 10, buy ? y + 8 : y - 24),
          color: Colors.white,
          size: 9.5,
          bold: true,
          bg: color.withValues(alpha: 0.98),
        );
      }

      if (latest != null) {
        final trade = latest;
        final endI = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        final startI = math.max(i0, trade.i);
        if (endI >= startI) {
          final xStart = xOf(startI.toDouble());
          final xEnd = math.min(
            w,
            math.max(xStart + 8, xOf(endI.toDouble()) + barW / 2),
          );
          void level(
            double price,
            String tag,
            Color color, {
            double width = 1,
            double? fromX,
          }) {
            if (!price.isFinite || !inY(price)) return;
            final y = yOf(price);
            _dashed(
              cv,
              fromX ?? xStart,
              xEnd,
              y,
              Paint()
                ..color = color.withOpacity(0.86)
                ..strokeWidth = width,
              dash: 4,
              gap: 3,
            );
            _txt(
              cv,
              'D $tag ${sym.fmt(price)}',
              Offset(xEnd - 3, y - 11),
              color: color,
              size: 8,
              bold: true,
              endAt: true,
            );
          }

          level(trade.entry, 'دخول', const Color(0xFFD8DEE9));
          if (trade.targetStage == 0 || trade.stopI <= trade.i) {
            level(trade.initialStop, 'وقف', _down, width: 1.5);
          } else {
            final stopX = xOf(trade.stopI.toDouble())
                .clamp(xStart, xEnd)
                .toDouble();
            if (stopX > xStart) {
              _dashed(
                cv,
                xStart,
                stopX,
                yOf(trade.initialStop),
                Paint()
                  ..color = _down.withOpacity(0.86)
                  ..strokeWidth = 1.5,
                dash: 4,
                gap: 3,
              );
            }
            level(
              trade.activeStop,
              'وقف / تعادل',
              _down,
              width: 1.5,
              fromX: stopX,
            );
          }
          level(trade.target1, 'T1', _up);
          level(trade.target2, 'T2', _up, width: 1.5);
          if (trade.exitI >= 0) {
            _txt(
              cv,
              trade.exitReason,
              Offset(xEnd - 3, yOf(trade.entry) + 13),
              color: AppColors.text,
              size: 8,
              bg: AppColors.surface,
              rtl: true,
              endAt: true,
            );
          }
        }
      }
    }

    // TR — BOS/FVG/retest مع منطقة الانتظار ومستويات الصفقة.
    if (L.tr && tr != null) {
      const trUp = Color(0xFF29D391), trDown = Color(0xFFFF6B7A);
      for (final setup in tr!.setups) {
        final start = _idxOf(setup.zoneTs);
        final x0 = math.max(0.0, xOf(start.toDouble()) - barW / 2).toDouble();
        if (x0 > w) continue;
        final col = setup.dir > 0 ? trUp : trDown;
        final rect = Rect.fromLTRB(
          x0,
          yOf(setup.top),
          w,
          math.max(yOf(setup.bottom), yOf(setup.top) + 2).toDouble(),
        );
        cv.drawRect(rect, Paint()..color = col.withOpacity(0.12));
        cv.drawRect(
          rect,
          Paint()
            ..color = col.withOpacity(0.65)
            ..style = PaintingStyle.stroke,
        );
        _txt(
          cv,
          setup.dir > 0 ? 'TR FVG شراء' : 'TR FVG بيع',
          Offset(x0 + 4, yOf(setup.top) + 1),
          color: col,
          size: 8.5,
          bold: true,
        );
      }

      TRTrade? latest;
      for (final trade in tr!.trades) {
        final end = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        if (trade.i > i1 || end < i0) continue;
        latest = trade;
        if (trade.i < i0) continue;
        final buy = trade.dir > 0;
        final col = buy ? trUp : trDown;
        final x = xOf(trade.i.toDouble());
        final y = yOf(c[trade.i].close);
        final tri = Path();
        if (buy) {
          tri
            ..moveTo(x, y - 10)
            ..lineTo(x - 8, y + 5)
            ..lineTo(x + 8, y + 5)
            ..close();
        } else {
          tri
            ..moveTo(x, y + 10)
            ..lineTo(x - 8, y - 5)
            ..lineTo(x + 8, y - 5)
            ..close();
        }
        cv.drawPath(tri, Paint()..color = col);
        cv.drawPath(
          tri,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        _txt(
          cv,
          buy ? 'TR BUY' : 'TR SELL',
          Offset(x + 9, buy ? y + 7 : y - 22),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: col.withOpacity(0.95),
        );
      }
      final setup = tr!.latestSetup;
      if (latest == null && setup != null && setup.bosI <= i1) {
        final x = xOf(setup.bosI.toDouble());
        final y = yOf((setup.top + setup.bottom) / 2);
        _txt(
          cv,
          setup.dir > 0 ? 'TR BOS ▲' : 'TR BOS ▼',
          Offset(x + 8, setup.dir > 0 ? y + 8 : y - 20),
          color: Colors.white,
          size: 8.5,
          bold: true,
          bg: (setup.dir > 0 ? trUp : trDown).withOpacity(0.9),
        );
      }
      if (latest != null) {
        final end = latest!.exitI < 0 ? i1 : math.min(latest!.exitI, i1);
        final x0 = math.max(0.0, xOf(latest!.i.toDouble())).toDouble();
        final x1 = math
            .min(w, math.max(x0 + 8, xOf(end.toDouble()) + barW / 2))
            .toDouble();
        void level(double p, String tag, Color col, {double width = 1}) {
          if (!p.isFinite || !inY(p)) return;
          final y = yOf(p);
          _dashed(
            cv,
            x0,
            x1,
            y,
            Paint()
              ..color = col.withOpacity(0.86)
              ..strokeWidth = width,
            dash: 4,
            gap: 3,
          );
          _txt(
            cv,
            'TR $tag ${sym.fmt(p)}',
            Offset(x1 - 3, y - 11),
            color: col,
            size: 8,
            bold: true,
            endAt: true,
          );
        }

        level(latest!.entry, 'دخول', const Color(0xFFD8DEE9));
        level(latest!.initialStop, 'وقف', trDown, width: 1.5);
        level(latest!.tp1, 'TP1', trUp);
        level(latest!.tp2, 'TP2', trUp);
        level(latest!.tp3, 'TP3', trUp, width: 1.5);
        if (latest!.exitI >= 0)
          _txt(
            cv,
            latest!.exitReason,
            Offset(x1 - 3, yOf(latest!.entry) + 13),
            color: AppColors.text,
            size: 8,
            bg: AppColors.surface,
            rtl: true,
            endAt: true,
          );
      }
    }

    // AN0 — لا تظهر إلا بعد الاتجاه وسحب السيولة وBOS/FVG وإعادة الاختبار المؤكدة.
    if (L.an0 && an0 != null) {
      const an0Buy = Color(0xFF32D6C5), an0Sell = Color(0xFFFF806E);
      AN0Signal? latestVisibleAn0;
      for (final candidate in an0!.signals) {
        if (candidate.index >= i0 && candidate.index <= i1) {
          latestVisibleAn0 = candidate;
        }
      }
      for (final signal in an0!.signals) {
        if (signal.index < i0 || signal.index > i1) continue;
        final buy = signal.direction > 0;
        final color = buy ? an0Buy : an0Sell;
        final x = xOf(signal.index.toDouble());
        final anchor = buy
            ? Offset(x, yOf(c[signal.index].low) + 10)
            : Offset(x, yOf(c[signal.index].high) - 10);
        _loBalloon(
          cv,
          buy ? 'AN0 شراء' : 'AN0 بيع',
          anchor,
          color,
          above: !buy,
          maxW: w,
          maxH: h,
        );
      }

      final signal = latestVisibleAn0;
      if (signal != null) {
        final signalColor = signal.direction > 0 ? an0Buy : an0Sell;
        final fromX = math
            .max(0.0, xOf(signal.bosIndex.toDouble()) - barW / 2)
            .toDouble();
        final toX = math
            .min(
              w,
              math.max(fromX + 2, xOf(signal.index.toDouble()) + barW / 2),
            )
            .toDouble();
        final y1 = yOf(signal.fvgTop), y2 = yOf(signal.fvgBottom);
        final zone = Rect.fromLTRB(
          fromX,
          math.min(y1, y2),
          toX,
          math.max(y1, y2),
        );
        cv.drawRect(zone, Paint()..color = signalColor.withOpacity(0.09));
        cv.drawRect(
          zone,
          Paint()
            ..color = signalColor.withOpacity(0.48)
            ..style = PaintingStyle.stroke,
        );

        final xStart = xOf(signal.index.toDouble());
        final xEnd = math
            .min(
              w,
              math.max(
                xStart + 8,
                xOf(math.min(i1, signal.index + 20).toDouble()) + barW / 2,
              ),
            )
            .toDouble();
        void level(
          double price,
          String label,
          Color color, {
          double width = 1,
        }) {
          if (!price.isFinite || !inY(price)) return;
          final y = yOf(price);
          _dashed(
            cv,
            xStart,
            xEnd,
            y,
            Paint()
              ..color = color.withOpacity(0.88)
              ..strokeWidth = width,
            dash: 4,
            gap: 3,
          );
          _txt(
            cv,
            'AN0 $label ${sym.fmt(price)}',
            Offset(xEnd - 3, y - 11),
            color: color,
            size: 8,
            bold: true,
            endAt: true,
          );
        }

        level(signal.entry, 'دخول', const Color(0xFFD8DEE9));
        level(signal.invalidation, 'إبطال', an0Sell, width: 1.4);
        level(signal.target, 'هدف 1.5R', an0Buy, width: 1.3);
      }
    }

    // LO — مجرى سيولة متوهج: تغيير بصري فقط، دون تغيير منطق الإشارات.
    if (L.lo && lor != null) {
      const buyColor = Color(0xFF16C784);
      const sellColor = Color(0xFFEA3943);
      const riverColor = Color(0xFF35D8D0);
      const targetColor = Color(0xFFFFC857);
      final liquidityLine = lor!.movingLiquidity;
      if (liquidityLine.length == n) {
        double? latestLevel;
        var latestIndex = -1;
        for (
          var i = math.min(i1, liquidityLine.length - 1).toInt();
          i >= i0;
          i--
        ) {
          final price = liquidityLine[i];
          if (price != null && price.isFinite) {
            latestLevel = price;
            latestIndex = i;
            break;
          }
        }
        if (latestLevel != null && latestIndex >= 0 && inY(latestLevel)) {
          final y = yOf(latestLevel);
          final startI = math.max(i0, latestIndex - 18);
          final x0 = math.max(0.0, xOf(startI.toDouble()) - barW / 2);
          final x1 = math
              .min(w, xOf(latestIndex.toDouble()) + barW * 2.5)
              .toDouble();
          cv.save();
          cv.clipRect(Rect.fromLTWH(0, 0, w, h));
          // خط واحد رفيع للمستوى الحالي فقط؛ لا يتم رسم التاريخ السابق.
          cv.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(x0, y - 2, x1, y + 2),
              const Radius.circular(2),
            ),
            Paint()..color = riverColor.withValues(alpha: 0.22),
          );
          cv.drawLine(
            Offset(x0, y),
            Offset(x1, y),
            Paint()
              ..color = riverColor
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round,
          );
          final marker = Path()
            ..moveTo(x1, y)
            ..lineTo(x1 - 7, y - 5)
            ..lineTo(x1 - 7, y + 5)
            ..close();
          cv.drawPath(marker, Paint()..color = riverColor);
          cv.restore();
          _txt(
            cv,
            'سيولة  ${sym.fmt(latestLevel)}',
            Offset(math.max(4.0, x1 - 8), y - 16),
            color: riverColor,
            size: 8.5,
            bold: true,
            bg: const Color(0xDD111827),
            endAt: true,
          );
        }
      }

      LiquidityTrade? latestTrade;
      for (final trade in lor!.trades) {
        final tradeEnd = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        if (trade.i > i1 || tradeEnd < i0) continue;
        latestTrade = trade;
        if (trade.i < i0) continue;
        final buy = trade.dir > 0;
        final color = buy ? buyColor : sellColor;
        final x = xOf(trade.i.toDouble());
        final candle = c[trade.i];
        final anchor = buy
            ? Offset(x, yOf(candle.low) + 10)
            : Offset(x, yOf(candle.high) - 10);
        _loBalloon(
          cv,
          buy ? 'BUY' : 'SELL',
          anchor,
          color,
          above: !buy,
          maxW: w,
          maxH: h,
        );
      }

      if (latestTrade != null) {
        final trade = latestTrade;
        final endI = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        final startI = math.max(i0, trade.i);
        if (endI >= startI) {
          final x0 = xOf(startI.toDouble());
          final x1 = math
              .min(w, math.max(x0 + 8, xOf(endI.toDouble()) + barW / 2))
              .toDouble();
          void target(double price, String label) {
            if (!inY(price)) return;
            final y = yOf(price);
            _txt(
              cv,
              '$label  ${sym.fmt(price)}',
              Offset(x1 - 9, y),
              color: targetColor,
              size: 8,
              bold: true,
              bg: const Color(0xDD3A2D13),
              rtl: true,
              endAt: true,
            );
          }

          target(trade.tp1, 'TP1');
          target(trade.tp2, 'TP2');
          target(trade.tp3, 'TP3');
          if (trade.exitI >= 0) {
            _txt(
              cv,
              trade.exitReason,
              Offset(x1 - 3, yOf(trade.entry) + 13),
              color: AppColors.text,
              size: 8,
              bg: AppColors.surface,
              rtl: true,
              endAt: true,
            );
          }
        }
      }
    }

    // VO — لا تظهر الإشارة إلا بعد اجتماع سحب السيولة وكسر الهيكل.
    if (L.quantum && quantum != null && quantum!.eproAverage.length == n) {
      void drawQuantumLine(List<double> values, Color color, double width) {
        final path = Path();
        var open = false;
        for (var i = i0; i <= i1 && i < values.length; i++) {
          if (!values[i].isFinite) {
            open = false;
            continue;
          }
          final p = Offset(xOf(i.toDouble()), yOf(values[i]));
          if (open) {
            path.lineTo(p.dx, p.dy);
          } else {
            path.moveTo(p.dx, p.dy);
            open = true;
          }
        }
        cv.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width,
        );
      }

      drawQuantumLine(quantum!.eproAverage, const Color(0xFFB66DFF), 1.65);
      QuantumTrade? latest;
      for (final trade in quantum!.trades) {
        final end = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        if (trade.i > i1 || end < i0) continue;
        latest = trade;
        if (trade.i < i0) continue;
        final buy = trade.dir > 0;
        final col = buy ? const Color(0xFF20D6A0) : const Color(0xFFFF5D73);
        final x = xOf(trade.i.toDouble());
        final y = buy ? yOf(c[trade.i].low) + 8 : yOf(c[trade.i].high) - 8;
        final arrow = Path();
        if (buy) {
          arrow
            ..moveTo(x, y)
            ..lineTo(x - 6, y + 10)
            ..lineTo(x + 6, y + 10)
            ..close();
        } else {
          arrow
            ..moveTo(x, y)
            ..lineTo(x - 6, y - 10)
            ..lineTo(x + 6, y - 10)
            ..close();
        }
        cv.drawPath(arrow, Paint()..color = col);
        _txt(
          cv,
          buy ? 'VO BUY' : 'VO SELL',
          Offset(x - 17, buy ? y + 11 : y - 23),
          color: Colors.white,
          size: 8,
          bold: true,
          bg: col,
        );
        _txt(
          cv,
          '${trade.score}/6',
          Offset(x - 10, buy ? y + 22 : y - 34),
          color: col,
          size: 7,
          bold: true,
        );
      }
      if (latest != null) {
        final trade = latest!;
        final endI = trade.exitI < 0 ? i1 : math.min(trade.exitI, i1);
        final startI = math.max(i0, trade.i);
        if (endI >= startI) {
          final x0 = xOf(startI.toDouble());
          final x1 = math
              .min(w, math.max(x0 + 8, xOf(endI.toDouble()) + barW / 2))
              .toDouble();
          void level(double price, String tag, Color color) {
            if (!price.isFinite || !inY(price)) return;
            final y = yOf(price);
            _dashed(
              cv,
              x0,
              x1,
              y,
              Paint()
                ..color = color.withOpacity(0.78)
                ..strokeWidth = 1,
              dash: 4,
              gap: 3,
            );
            _txt(
              cv,
              'VO $tag ${sym.fmt(price)}',
              Offset(x1 - 3, y - 11),
              color: color,
              size: 8,
              bold: true,
              endAt: true,
            );
          }

          level(trade.entry, 'دخول', const Color(0xFFD8DEE9));
          level(trade.stop, 'وقف', _down);
          level(trade.tp1, 'TP1', const Color(0xFF20D6A0));
          level(trade.tp2, 'TP2', const Color(0xFF20D6A0));
          if (trade.exitI >= 0) {
            _txt(
              cv,
              trade.exitReason,
              Offset(x1 - 3, yOf(trade.entry) + 13),
              color: AppColors.text,
              size: 8,
              bg: AppColors.surface,
              rtl: true,
              endAt: true,
            );
          }
        }
      }
    }

    // OR — SMC: منطقة Order Block/FVG مع إشارة مؤكدة ومستويات الصفقة.
    if (L.or && smc != null) {
      for (final zone in smc!.zones) {
        final zStart = math.max(i0, zone.startI);
        final zEnd = math.min(i1, zone.bosI + 80);
        if (zEnd < zStart || !zone.hasOverlap) continue;
        final top = zone.overlapTop, bottom = zone.overlapBottom;
        if (!inY(top) && !inY(bottom)) continue;
        final color = zone.dir > 0
            ? const Color(0xFF20D6A0)
            : const Color(0xFFFF5D73);
        final rect = Rect.fromLTRB(
          xOf(zStart.toDouble()) - barW / 2,
          yOf(top),
          math.min(w, xOf(zEnd.toDouble()) + barW / 2),
          yOf(bottom),
        );
        cv.drawRect(
          rect,
          Paint()..color = color.withOpacity(zone.used ? 0.035 : 0.10),
        );
        cv.drawRect(
          rect,
          Paint()
            ..color = color.withOpacity(0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
      }
      SmcSignal? latest;
      for (final signal in smc!.signals) {
        if (signal.i > i1 || signal.i < i0) continue;
        latest = signal;
        final buy = signal.dir > 0;
        final color = buy ? const Color(0xFF20D6A0) : const Color(0xFFFF5D73);
        final x = xOf(signal.i.toDouble());
        final y = buy ? yOf(c[signal.i].low) + 9 : yOf(c[signal.i].high) - 9;
        final arrow = Path();
        if (buy) {
          arrow
            ..moveTo(x, y)
            ..lineTo(x - 7, y + 11)
            ..lineTo(x + 7, y + 11)
            ..close();
        } else {
          arrow
            ..moveTo(x, y)
            ..lineTo(x - 7, y - 11)
            ..lineTo(x + 7, y - 11)
            ..close();
        }
        cv.drawPath(arrow, Paint()..color = color);
        _txt(
          cv,
          buy ? 'OR BUY' : 'OR SELL',
          Offset(x - 18, buy ? y + 12 : y - 24),
          color: Colors.white,
          size: 8,
          bold: true,
          bg: color,
        );
      }
      if (latest != null) {
        final signal = latest!;
        final x0 = xOf(math.max(i0, signal.i).toDouble());
        final x1 = math
            .min(w, math.max(x0 + 8, xOf(i1.toDouble()) + barW / 2))
            .toDouble();
        void level(double price, String tag, Color color) {
          if (!price.isFinite || !inY(price)) return;
          final y = yOf(price);
          _dashed(
            cv,
            x0,
            x1,
            y,
            Paint()
              ..color = color.withOpacity(0.78)
              ..strokeWidth = 1,
            dash: 4,
            gap: 3,
          );
          _txt(
            cv,
            'OR $tag ${sym.fmt(price)}',
            Offset(x1 - 3, y - 11),
            color: color,
            size: 8,
            bold: true,
            endAt: true,
          );
        }

        level(signal.entry, 'دخول', const Color(0xFFD8DEE9));
        level(signal.stop, 'وقف', _down);
        level(signal.tp1, 'TP1', const Color(0xFF20D6A0));
        level(signal.tp2, 'TP2', const Color(0xFF38BDF8));
      }
    }

    if (!L.fc) return;

    // شريط دقة توقع الشموع (أسفل الشارت): أخضر صح ، أحمر خطأ
    for (var i = i0; i <= i1 && i < fc.predHits.length; i++) {
      final v = fc.predHits[i];
      if (v == 0) continue;
      final x = xOf(i.toDouble());
      cv.drawRect(
        Rect.fromLTWH(x - barW * 0.35, h - 4, barW * 0.7, 3),
        Paint()..color = (v > 0 ? _up : _down).withOpacity(0.8),
      );
    }

    // الإشارات المرتقبة قبل حدوثها
    final xLast = xOf((n - 1).toDouble());
    for (final p in fc.pending) {
      final col = p.dir > 0 ? _up : _down;
      if (inY(p.trigger)) {
        final y = yOf(p.trigger);
        _dashed(
          cv,
          xLast - barW * 6,
          w,
          y,
          Paint()
            ..color = col
            ..strokeWidth = 1.4,
          dash: 6,
          gap: 3,
        );
        _txt(
          cv,
          '${p.dir > 0 ? 'شراء فوق' : 'بيع تحت'} ${sym.fmt(p.trigger)}',
          Offset(xLast - barW * 6, y - 13),
          color: Colors.white,
          size: 9,
          bold: true,
          bg: col.withOpacity(0.85),
          rtl: true,
        );
      }
      if (inY(p.sl)) {
        _dashed(
          cv,
          xLast + barW,
          w,
          yOf(p.sl),
          Paint()
            ..color = _down.withOpacity(0.6)
            ..strokeWidth = 1,
          dash: 2,
          gap: 3,
        );
      }
      if (inY(p.tp1)) {
        _dashed(
          cv,
          xLast + barW,
          w,
          yOf(p.tp1),
          Paint()
            ..color = _up.withOpacity(0.6)
            ..strokeWidth = 1,
          dash: 2,
          gap: 3,
        );
      }
    }

    // الشمعة القادمة المتوقعة (شبحية)
    final nb = fc.next;
    if (nb != null && fc.showNext) {
      final x = xOf(n.toDouble());
      if (x < w) {
        final up = nb.pUp >= 0.5;
        final col = !nb.clear ? AppColors.muted : (up ? _up : _down);
        final bw = math.max(2.0, barW * 0.7);
        cv.drawLine(
          Offset(x, yOf(nb.high)),
          Offset(x, yOf(nb.low)),
          Paint()
            ..color = col.withOpacity(0.5)
            ..strokeWidth = 1,
        );
        final yo = yOf(nb.open), yc = yOf(nb.close);
        final r = Rect.fromLTRB(
          x - bw / 2,
          math.min(yo, yc),
          x + bw / 2,
          math.max(math.max(yo, yc), math.min(yo, yc) + 2),
        );
        cv.drawRect(r, Paint()..color = col.withOpacity(0.3));
        cv.drawRect(
          r,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        final pct = ((up ? nb.pUp : 1 - nb.pUp) * 100).toStringAsFixed(0);
        _txt(
          cv,
          nb.clear ? '${up ? '+' : '-'} $pct%' : '؟',
          Offset(x - 12, up ? yOf(nb.high) - 14 : yOf(nb.low) + 3),
          color: col,
          size: 10,
          bold: true,
        );
      }
    }
  }

  /// علامات Alka: "Alka شراء ▲" تحت الشمعة و "Alka بيع ▼" فوقها، مع نتيجة الصفقة.
  /// علامات شراء/بيع بأسلوب Alka لأي مؤشر: "TAG شراء ▲" تحت الشمعة و "TAG بيع ▼" فوقها،
  /// مع نتيجة الصفقة، وخطوط الصفقة المفتوحة، والإشارة المنتظرة. [border] لون إطار مميز (ALL ذهبي).
  int _newestDir = 0; // اتجاه أحدث صفقة مفتوحة في الطبقات المرسومة

  void _paintTagged(
    Canvas cv,
    double w,
    double barW,
    double Function(double) xOf,
    double Function(double) yOf,
    bool Function(double) inY,
    int i0,
    int i1,
    List<PastSignal> signals,
    List<PendingSetup> pending,
    String tag,
    Color? border, {
    Color upCol = const Color(0xFF00C853),
    Color downCol = const Color(0xFFFF1744),
    bool darkText = false,
    List<String>? sources,
    List<String>? pendingSrc,
    List<String>? tagPer,
    List<String>? pendTagPer,
    List<int>? starsPer,
    List<bool>? weakPer,
  }) {
    final n = c.length;
    final placed = <Rect>[]; // لافتات مرسومة: نزيح الجديدة حتى لا تتراكب
    for (final (si, sg) in signals.indexed) {
      if (sg.i < i0 || sg.i > i1 || sg.i >= n) continue;
      final buy = sg.dir > 0;
      // إشارات 0.1 داخل Mp تحتفظ بلونها (أزرق/أصفر)
      final z = sources != null && si < sources.length && sources[si] == '0.1';
      final weak = weakPer != null && si < weakPer.length && weakPer[si];
      final col0 = z ? (buy ? zeroUp : zeroDown) : (buy ? upCol : downCol);
      // الإشارة الضعيفة: باهتة
      final col = weak
          ? Color.alphaBlend(col0.withOpacity(0.38), AppColors.bg)
          : col0;
      final txtCol = weak
          ? Colors.white70
          : ((darkText || z) && !buy ? AppColors.onAccent : Colors.white);
      final x = xOf(sg.i.toDouble());
      final k = c[sg.i];
      final tp = TextPainter(
        text: TextSpan(
          text:
              '${tagPer != null && si < tagPer.length ? tagPer[si] : tag} ${buy ? 'شراء' : 'بيع'}'
                  .trim(),
          style: TextStyle(
            fontFamily: chartFont,
            color: txtCol,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      // نجوم الثقة (مرسومة كأشكال حتى لا تعتمد على خط الإيموجي)
      final ns = starsPer != null && si < starsPer.length ? starsPer[si] : -1;
      const starW = 10.0;
      final starsW = ns < 0 ? 0.0 : (ns == 0 ? starW : ns * starW) + 3;
      final bw = tp.width + 10 + starsW, bh = tp.height + 4;
      // سهم صغير يشير للشمعة + لافتة ملونة
      final tipY = buy ? yOf(k.low) + 3 : yOf(k.high) - 3;
      // لا ترتفع اللافتة فوق شريط الأسعار العلوي، ونزيحها إذا تراكبت مع لافتة سابقة
      var boxY = buy ? tipY + 7 : math.max(40.0, tipY - 7 - bh);
      for (var guard = 0; guard < 6; guard++) {
        final rr = Rect.fromLTWH(x - bw / 2, boxY, bw, bh + 13);
        final hit = placed.where((p) => p.overlaps(rr)).toList();
        if (hit.isEmpty) break;
        boxY = buy
            ? hit.map((p) => p.bottom).reduce(math.max) + 2
            : hit.map((p) => p.top).reduce(math.min) - bh - 15;
      }
      placed.add(
        Rect.fromLTWH(x - bw / 2, buy ? boxY : boxY - 13, bw, bh + 13),
      );
      final arrow = Path()
        ..moveTo(x, tipY)
        ..lineTo(x - 5, buy ? tipY + 7 : tipY - 7)
        ..lineTo(x + 5, buy ? tipY + 7 : tipY - 7)
        ..close();
      cv.drawPath(arrow, Paint()..color = col);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - bw / 2, boxY, bw, bh),
        const Radius.circular(5),
      );
      cv.drawRRect(r, Paint()..color = col);
      cv.drawRRect(
        r,
        Paint()
          ..color = weak
              ? col0.withOpacity(0.7)
              : (border ?? Colors.white.withOpacity(0.85))
          ..style = PaintingStyle.stroke
          ..strokeWidth = border == null || weak ? 1 : 2,
      );
      tp.paint(cv, Offset(x + bw / 2 - 5 - tp.width, boxY + 2));
      if (ns >= 0) {
        // النجوم يسار النص: ذهبية ممتلئة، أو نجمة فارغة واحدة لإشارة بلا موافقة
        for (var q = 0; q < (ns == 0 ? 1 : ns); q++) {
          final cx = x - bw / 2 + 5 + starW / 2 + q * starW, cy = boxY + bh / 2;
          final path = _starPath(cx, cy, 4.6);
          if (ns == 0) {
            cv.drawPath(
              path,
              Paint()
                ..color = Colors.white.withOpacity(0.8)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1,
            );
          } else {
            cv.drawPath(path, Paint()..color = const Color(0xFFFFD54F));
            cv.drawPath(
              path,
              Paint()
                ..color = Colors.black.withOpacity(0.35)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.6,
            );
          }
        }
      }
      // النتيجة تحت/فوق اللافتة
      if (sg.result != 0 || sg.exitI >= 0) {
        final rm = sg.rMultiple;
        final txt = '${rm >= 0 ? '+' : ''}${rm.toStringAsFixed(1)}R';
        _txt(
          cv,
          txt,
          Offset(x - 18, buy ? boxY + bh + 2 : boxY - 13),
          color: sg.result > 0
              ? const Color(0xFF00E676)
              : const Color(0xFFFF8A80),
          size: 9,
          bold: true,
        );
      } else {
        final rev = _newestDir != 0 && sg.dir != _newestDir;
        _txt(
          cv,
          rev ? 'انعكست' : 'مفتوحة',
          Offset(x - 16, buy ? boxY + bh + 2 : boxY - 13),
          color: rev ? AppColors.muted : AppColors.gold,
          size: 9,
          bold: true,
          rtl: true,
        );
      }
    }
    // صفقات مفتوحة (قد تكون صفقتان: شراء + بيع): خطوط الدخول والوقف والهدف
    for (final sg in signals.where(
      (x) => x.exitI < 0 && (_newestDir == 0 || x.dir == _newestDir),
    )) {
      final x0 = math.max(0.0, xOf(sg.i.toDouble()));
      void ln(double p, Color col, String t) {
        if (!inY(p)) return;
        _dashed(
          cv,
          x0,
          w,
          yOf(p),
          Paint()
            ..color = col
            ..strokeWidth = 1.2,
          dash: 5,
          gap: 3,
        );
        _axis.add((yOf(p), sym.fmt(p), t, col));
      }

      ln(sg.entry, const Color(0xFF9AA5B8), 'دخول');
      ln(sg.curStop.isNaN ? sg.sl : sg.curStop, _down, 'وقف');
      ln(sg.tp1, _up, 'TP1');
      ln(sg.tp2, _up.withOpacity(0.8), 'TP2');
    }
    for (final (pi, p) in pending.indexed) {
      if (!inY(p.trigger)) continue;
      final pz =
          pendingSrc != null &&
          pi < pendingSrc.length &&
          pendingSrc[pi] == '0.1';
      final col = pz
          ? (p.dir > 0 ? zeroUp : zeroDown)
          : (p.dir > 0 ? upCol : downCol);
      final xl = xOf((n - 1).toDouble()) - barW * 6;
      _dashed(
        cv,
        xl,
        w,
        yOf(p.trigger),
        Paint()
          ..color = col
          ..strokeWidth = 1.4,
        dash: 6,
        gap: 3,
      );
      _txt(
        cv,
        '${pendTagPer != null && pi < pendTagPer.length ? pendTagPer[pi] : tag} ${p.dir > 0 ? 'شراء فوق' : 'بيع تحت'}',
        Offset(xl, yOf(p.trigger) - 13),
        color: (darkText || pz) && p.dir < 0
            ? AppColors.onAccent
            : Colors.white,
        size: 9,
        bold: true,
        bg: col.withOpacity(0.85),
        rtl: true,
      );
      _axis.add((yOf(p.trigger), sym.fmt(p.trigger), 'دخول', col));
      if (inY(p.sl)) {
        _dashed(
          cv,
          xl,
          w,
          yOf(p.sl),
          Paint()
            ..color = _down.withOpacity(0.6)
            ..strokeWidth = 1,
          dash: 3,
          gap: 3,
        );
        _axis.add((yOf(p.sl), sym.fmt(p.sl), 'وقف', _down));
      }
      if (inY(p.tp1)) {
        _dashed(
          cv,
          xl,
          w,
          yOf(p.tp1),
          Paint()
            ..color = _up.withOpacity(0.6)
            ..strokeWidth = 1,
          dash: 3,
          gap: 3,
        );
        _axis.add((yOf(p.tp1), sym.fmt(p.tp1), 'TP1', _up));
      }
    }
  }

  Path _starPath(double cx, double cy, double r) {
    final p = Path();
    for (var k = 0; k < 10; k++) {
      final rr = k.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + k * math.pi / 5;
      final pt = Offset(cx + rr * math.cos(a), cy + rr * math.sin(a));
      if (k == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    return p..close();
  }

  /// لافتات المحور: السعر على المحور واسم المستوى بجانبه، مع إزاحة رأسية تمنع التداخل
  /// (وتتجنب لافتة السعر الحالي).
  void _paintAxisTags(Canvas cv, double w, double h, double lastY) {
    if (_axis.isEmpty) return;
    // نفس المستوى من أكثر من مؤشر (مثل النجوم و SM لنفس الصفقة) يُرسم مرة واحدة
    final seen = <String>{};
    final tags = [
      for (final t in _axis)
        if (seen.add('${t.$3}|${t.$2}')) t,
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    const gap = 16.0;
    final ys = <double>[];
    for (final t in tags) {
      var y = t.$1.clamp(30.0, h - 10).toDouble();
      if (ys.isNotEmpty && y < ys.last + gap) y = ys.last + gap;
      // تجنب لافتة السعر الحالي والعداد
      if (y > lastY - 15 && y < lastY + 31)
        y = t.$1 < lastY + 6 ? lastY - 15 : lastY + 31;
      if (ys.isNotEmpty && y < ys.last + gap) y = ys.last + gap;
      ys.add(y);
    }
    for (var i = 0; i < tags.length; i++) {
      final (py, price, name, col) = tags[i];
      final y = ys[i];
      // وصلة صغيرة لو أُزيحت اللافتة عن مستواها
      if ((y - py).abs() > 2) {
        cv.drawLine(
          Offset(w - 2, py),
          Offset(w + 2, y),
          Paint()
            ..color = col.withOpacity(0.7)
            ..strokeWidth = 1,
        );
      }
      _pill(cv, price, Offset(w + 1, y - 7), col, bold: true);
      final tp = TextPainter(
        text: TextSpan(
          text: name,
          style: TextStyle(
            fontFamily: chartFont,
            color: col,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(w - tp.width - 10, y - 7, tp.width + 8, tp.height + 1),
        const Radius.circular(3),
      );
      cv.drawRRect(r, Paint()..color = AppColors.bg.withOpacity(0.9));
      cv.drawRRect(
        r,
        Paint()
          ..color = col.withOpacity(0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      tp.paint(cv, Offset(w - tp.width - 6, y - 7));
    }
  }

  /// سطر واحد مختصر تحت شريط الأسعار: دقة المؤشرين + اتجاه AAB Algo.
  void _legend(Canvas cv, double w) {
    final fc = f!;
    final spans = <TextSpan>[];
    void part(String t, Color col) {
      if (spans.isNotEmpty) {
        spans.add(
          const TextSpan(
            text: '  •  ',
            style: TextStyle(color: AppColors.muted),
          ),
        );
      }
      spans.add(
        TextSpan(
          text: t,
          style: TextStyle(color: col, fontWeight: FontWeight.w700),
        ),
      );
    }

    if (L.dm && dmr != null && dmr!.closed > 0) {
      final a = dmr!;
      part(
        'DM ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.king && kingr != null && kingr!.res.closed > 0) {
      final a = kingr!.res;
      part(
        'King ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.aiak && akr != null && akr!.closed > 0) {
      final a = akr!;
      part(
        'AK ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? _up : _down,
      );
    }
    if (L.pq && pqr != null && pqr!.closed > 0) {
      final a = pqr!;
      part(
        'PQ ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? _up : _down,
      );
    }
    if (L.lt && ltr != null && tf == '1d' && ltr!.closed > 0) {
      final a = ltr!;
      part(
        'LT ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? const Color(0xFF4FC3F7) : _down,
      );
    }
    if (L.star && starr != null && starr!.res.closed > 0) {
      final a = starr!.res;
      part(
        'نجوم ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.st && str != null && str!.res.closed > 0) {
      final a = str!.res;
      part(
        'ST ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.km && kmr != null && kmr!.closed > 0) {
      final a = kmr!;
      part(
        'KM ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.sm && smr != null && smr!.closed > 0) {
      final a = smr!;
      part(
        'SM ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? const Color(0xFF00E676) : _down,
      );
    }
    if (L.mp && mr != null && mr!.closed > 0) {
      final a = mr!;
      part(
        'Mp ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.all && ar != null && ar!.closed > 0) {
      final a = ar!;
      part(
        'ALL ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? AppColors.gold : _down,
      );
    }
    if (L.zero && zr != null && zr!.closed > 0) {
      final a = zr!;
      part(
        '0.1 ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? zeroUp : _down,
      );
    }
    if (L.alka && ak != null && ak!.closed > 0) {
      final a = ak!;
      part(
        'Alka ${(a.winRate * 100).toStringAsFixed(0)}% (${a.wins}/${a.closed})',
        a.winRate >= 0.5 ? const Color(0xFF00E676) : _down,
      );
    }
    if (L.sigs && fc.closed > 0) {
      part(
        'AAB ${(fc.winRate * 100).toStringAsFixed(0)}% (${fc.wins}/${fc.closed})',
        fc.winRate >= 0.5 ? _up : _down,
      );
    }
    if (_algoOn) {
      final t = al!.trend.last, p = al!.power.last;
      part(
        'Algo ${t > 0
            ? 'صاعد'
            : t < 0
            ? 'هابط'
            : '-'} ${p == 2
            ? 'قوي'
            : p == 1
            ? 'متوسط'
            : 'ضعيف'}',
        t > 0 ? _up : (t < 0 ? _down : AppColors.muted),
      );
    }
    if (spans.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
        style: TextStyle(fontFamily: chartFont, fontSize: 10),
        children: spans,
      ),
      textDirection: TextDirection.rtl,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: math.max(120.0, w - 16));
    cv.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4, 21, tp.width + 8, tp.height + 4),
        const Radius.circular(6),
      ),
      Paint()..color = AppColors.surface.withOpacity(0.92),
    );
    tp.paint(cv, const Offset(8, 23));
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}
