import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../analysis/gf_indicator.dart';
import '../analysis/aab_algo.dart';
import '../analysis/d_indicator.dart';
import '../analysis/lo_indicator.dart';
import '../analysis/alka.dart';
import '../analysis/zero_one.dart';
import '../analysis/sm_indicator.dart';
import '../analysis/all_indicator.dart';
import '../analysis/forecast.dart';
import '../analysis/indicators.dart';
import '../analysis/health.dart';
import '../analysis/st_indicator.dart';
import '../analysis/star_indicator.dart';
import '../analysis/lt_indicator.dart';
import '../analysis/pq_indicator.dart';
import '../analysis/king_indicator.dart';
import '../analysis/low_tf.dart';
import '../analysis/mtf.dart';
import '../analysis/fz_indicator.dart';
import '../analysis/vote_indicator.dart';
import '../analysis/quantum_indicator.dart';
import '../analysis/smc_indicator.dart';
import '../analysis/or_flow_indicator.dart';
import '../analysis/signal_memory.dart';
import '../analysis/q_indicator.dart';
import '../analysis/signal_engine.dart';
import '../analysis/tr_indicator.dart';
import '../analysis/an0_indicator.dart';
import '../data/symbols.dart';
import '../models.dart';
import '../services/gemini_service.dart';
import '../services/live_feed_service.dart';
import '../services/market_data_service.dart';
import '../services/news_service.dart';
import '../services/settings_service.dart';

class AppState extends ChangeNotifier {
  final _market = MarketDataService();
  final _gemini = GeminiService();
  final _newsSvc = NewsService();
  late final LiveFeed _feed;

  AppSettings settings = AppSettings();
  bool settingsLoaded =
      false; // صار true بعد قراءة الإعدادات والمفاتيح المحفوظة
  MarketSymbol symbol = allSymbols.first;
  String tf = '5m';
  int tab = 0;

  /// عدد الشموع المحمّلة لكل فريم
  static int candleCount(String tf) => tf == '1m' || tf == '5m'
      ? 600
      : tf == '4h'
      ? 1400
      : 500;

  bool chartFull = false; // شاشة كاملة للشارت: يخفي شريط التنقل أيضاً

  List<Candle> candles = [];
  List<Candle>? htf;
  DateTime? _htfAt;
  TradeSignal? signal;
  Forecast? forecast; // توصيات الشارت + توقع الشمعة القادمة
  AlgoResult?
  algo; // مؤشر AAB Algo (تلوين الشموع + خط الاتجاه + مناطق الانعكاس)
  AlgoResult? elgo; // Elgo مستقل بحساسية 2.5؛ دقته غير مثبتة
  DResult? dResult; // D مستقل: EPRO + اختراق مؤكد + مستويات ATR
  GfResult? gfResult; // GF: توافق EPRO + HH + FR وكسر هيكل مؤكد
  LOResult? loResult; // LO مستقل: تجمعات سيولة مؤكدة وسحب/استرداد المنطقة
  QuantumResult?
  quantumResult; // Quantum Structure: توافق الاتجاه والسيولة والهيكل
  TRResult? trResult; // TR: BOS + FVG + إعادة اختبار + Protected High/Low
  SmcResult? smcResult; // OR: أحدث نتيجة لمؤشر SMC المستخدم في الرسم
  OrFlowResult? orFlowResult; // OR Flow: الحزام البصري والضغط أسفل الشارت
  AN0Result?
  an0Result; // AN0: اتجاه + سحب سيولة + BOS + FVG وإعادة اختبار مؤكدة
  AlkaResult?
  alka; // مؤشر Alka (شموع الانعكاس عند الدعم/المقاومة و Volume Profile)
  AllResult? allR; // مؤشر ALL (دمج AAB و Alka + فلتر الشمعة الصغيرة)
  ZeroResult? zero; // مؤشر 0.1 (مصيدة سيولة + شمعة رفض)
  AllResult? voteR; // مؤشر الإجماع: إشارة إذا اتفق 5 مؤشرات أو أكثر من 7
  FzResult? fzR; // مؤشر FZ: مناطق الفيبوناتشي + ارتداد/كسر (بموافقة Mp)
  AllResult? mpR; // مؤشر Mp (دمج مؤشراتنا الأربعة: ALL + 0.1)
  AllResult? mp2R; // مؤشر Mp2: Mp مع فلتر 0.85 ATR لإشارات 0.1
  AllResult? primeR; // AAB Prime Adaptive: Mp2 مع تأكيدات متكيفة حسب الفريم
  AllResult? smR; // مؤشر SM (إشارات Mp التي يوافقها شريط المتوسطات)
  AllResult? kmR; // مؤشر KM (إشارات SM في السوق الهادئ)
  KingResult? kingR; // مؤشر King (ذكاء اصطناعي)
  AllResult? pqR; // مؤشر PQ (النجوم + SM + Alka في مؤشر واحد)
  AllResult? ltR; // مؤشر LT بعيد المدى (من الشموع اليومية)
  StarResult? starR; // مؤشر النجوم (كل إشارات Mp مع درجة الثقة)
  int starMin = 0; // أقل عدد نجوم يظهر
  int kingTop = 30; // King يعرض أعلى كم % ثقة (15 / 30 / 50 / 70)
  // فلتر الذكاء ثابت على SM و AAB: أعلى 30% حسب King
  // (اختبار لم يره، 1R: SM 56.7% → 60.5% ، AAB 56.0% → 62.4%)
  static const smAi = 30, aabAi = 30;
  AllResult? smView; // SM بعد فلتر الذكاء (للعرض)
  QResult? qR; // مؤشر Q: خريطة الاحتمالات
  // «فهم التوقيت»: نسخ العرض بعد فلتر King (أعلى 30%) — الأصل يبقى كما هو لأن King يستخدمه كمعلومات
  // اختبار لم يره (1R): Alka 56.0→59.6% • النجوم 56.5→61.3% (نجمتان: King 30%، وغيرها 15%) • PQ 56.5→61.3% • ST 56.9→60.6% • KM 58.9→63.3% • ALL 56.0→60.3%
  AlkaResult? alkaV;
  StarResult? starV;
  StResult? stV;
  AllResult? kmV, allV, pqV, mpV, mp2V, primeV;
  ZeroResult? zeroV;

  // ── King متعدد الفريمات: إشارات King من 5m و15m و1h على الشارت الحالي ──
  bool mtfOn = false;
  AllResult? mtfR;
  final Map<String, (List<Candle>, DateTime)> _mtfData = {};
  final Map<String, List<(PastSignal, int)>> _mtfSig = {};
  bool _mtfBusy = false;
  List<Candle> _long =
      const []; // شموع الفريم الحالي الطويلة (طلب واحد أكبر عند تشغيل MTF)

  void setMtf(bool on) {
    mtfOn = on;
    if (on) {
      _buildMtf();
      if (_long.length < mtfCount(tf, candleCount(tf)) * 0.9) {
        unawaited(
          refresh(),
        ); // طلب واحد أطول للفريم الحالي، ثم يُبنى الأعلى منه
      } else {
        unawaited(_refreshMtf());
      }
    } else {
      mtfR = null;
    }
    notifyListeners();
  }

  /// يبني الفريمات الأعلى من شموع الفريم الحالي (بدون أي طلب إضافي) ويحسب King عليها.
  Future<void> _refreshMtf() async {
    if (!mtfOn || _mtfBusy || candles.length < 50) return;
    _mtfBusy = true;
    final gen = _gen, sym = symbol;
    try {
      // الشموع الطويلة (من آخر طلب) + الأحدث منها في الشارت الحي
      final long = <Candle>[..._long];
      final lastT = long.isEmpty
          ? DateTime.fromMillisecondsSinceEpoch(0)
          : long.last.time;
      for (final k in candles) {
        if (k.time.isAfter(lastT)) long.add(k);
      }
      if (long.length < 50) return;
      for (final f in mtfHigher[tf] ?? const <String>[]) {
        final agg = aggregate(long, f, nowBarStart: candles.last.time);
        if (agg.length < 260) continue;
        final cached = _mtfData[f];
        if (cached != null &&
            cached.$1.isNotEmpty &&
            cached.$1.last.time == agg.last.time)
          continue; // لا شمعة أعلى جديدة
        final sigs = await _kingIso(
          agg,
          sym,
          f,
          daily == null ? null : List<Candle>.of(daily!),
          settings.alkaTp1,
          settings.rr2,
        );
        if (gen != _gen || !mtfOn) return;
        _mtfData[f] = (agg, DateTime.now());
        final kept = _mem.gate('MTF|$f', agg, [
          for (final x in sigs) x.$1,
        ]).toSet();
        _mtfSig[f] = [
          for (final x in sigs)
            if (kept.contains(x.$1)) x,
        ];
      }
      // الفريمات الأصغر: طلب لكل فريم، ويُعاد الطلب فقط بعد اكتمال شمعة جديدة منه
      for (final f in mtfLower[tf] ?? const <String>[]) {
        final cached = _mtfData['L$f'];
        final age = cached == null
            ? 1 << 30
            : DateTime.now().difference(cached.$2).inSeconds;
        if (age < (mtfMinutes[f]! * 60).clamp(300, 3600)) continue;
        try {
          final raw = await _market.fetch(
            sym,
            f,
            settings,
            count: f == '5m' ? 3000 : 1500,
          );
          if (gen != _gen || !mtfOn) return;
          // نحذف الشمعة الجارية (غير المكتملة)
          final ms = mtfMinutes[f]! * 60000;
          final now = DateTime.now().toUtc().millisecondsSinceEpoch;
          final lc = [
            for (final k in raw)
              if (k.time.millisecondsSinceEpoch + ms <= now) k,
          ];
          if (lc.length < 260) continue;
          final sigs = await _kingIso(
            lc,
            sym,
            f,
            daily == null ? null : List<Candle>.of(daily!),
            settings.alkaTp1,
            settings.rr2,
          );
          if (gen != _gen || !mtfOn) return;
          _mtfData['L$f'] = (lc, DateTime.now());
          final kept = _mem.gate('MTF|L$f', lc, [
            for (final x in sigs) x.$1,
          ]).toSet();
          _mtfSig['L$f'] = [
            for (final x in sigs)
              if (kept.contains(x.$1)) x,
          ];
        } catch (_) {}
      }
      _buildMtf();
      notifyListeners();
    } catch (_) {
    } finally {
      _mtfBusy = false;
    }
  }

  void _buildMtf() {
    if (!mtfOn || candles.length < 2) {
      mtfR = null;
      return;
    }
    final kr = kingR;
    final lists = <List<(PastSignal, int)>>[
      if (kr != null)
        [
          for (final x in kr.res.signals)
            (x, kr.stars(x.i, x.dir) < 1 ? 1 : kr.stars(x.i, x.dir)),
        ],
    ];
    for (final f in mtfHigher[tf] ?? const <String>[]) {
      final d = _mtfData[f], sg = _mtfSig[f];
      if (d == null || sg == null) continue;
      lists.add(mapSignals(sg, d.$1, f, candles));
    }
    for (final f in mtfLower[tf] ?? const <String>[]) {
      final d = _mtfData['L$f'], sg = _mtfSig['L$f'];
      if (d == null || sg == null) continue;
      lists.add(mapSignals(sg, d.$1, f, candles, allowLast: true));
    }
    mtfR = mtfResult(mergeSignals(lists));
  }

  // ── Fast: King (أعلى 50%) من 5m و15m و1h على الشارت الحالي — إشارات أكثر ──
  bool fastOn = false;
  AllResult? fastR;
  final Map<String, (List<Candle>, DateTime)> _fastData = {};
  final Map<String, List<(PastSignal, int)>> _fastSig = {};
  bool _fastBusy = false;

  void setFast(bool on) {
    fastOn = on;
    if (on) {
      _buildFast();
      unawaited(_refreshFast());
    } else {
      fastR = null;
    }
    notifyListeners();
  }

  Future<void> _refreshFast() async {
    if (!fastOn || _fastBusy || candles.length < 50) return;
    _fastBusy = true;
    final gen = _gen, sym = symbol, cur = tf;
    try {
      for (final f in fastFrames) {
        final ms = mtfMinutes[f]! * 60000;
        List<Candle> lc;
        final cached = _fastData[f];
        if (f == cur) {
          lc = candles.sublist(0, candles.length - 1); // الشموع المكتملة فقط
          if (cached != null &&
              cached.$1.isNotEmpty &&
              cached.$1.last.time == lc.last.time)
            continue;
        } else {
          final age = cached == null
              ? 1 << 30
              : DateTime.now().difference(cached.$2).inSeconds;
          if (age < (mtfMinutes[f]! * 60).clamp(300, 3600)) continue;
          final raw = await _market.fetch(
            sym,
            f,
            settings,
            count: f == '5m'
                ? 3000
                : f == '15m'
                ? 1500
                : 1000,
          );
          if (gen != _gen || !fastOn) return;
          final now = DateTime.now().toUtc().millisecondsSinceEpoch;
          lc = [
            for (final k in raw)
              if (k.time.millisecondsSinceEpoch + ms <= now) k,
          ];
        }
        if (lc.length < 260) continue;
        final sigs = await _kingIso(
          lc,
          sym,
          f,
          daily == null ? null : List<Candle>.of(daily!),
          settings.alkaTp1,
          settings.rr2,
          top: 50,
        );
        if (gen != _gen || !fastOn) return;
        _fastData[f] = (lc, DateTime.now());
        final kept = _mem.gate('Fast|$f', lc, [
          for (final x in sigs) x.$1,
        ]).toSet();
        _fastSig[f] = [
          for (final x in sigs)
            if (kept.contains(x.$1)) x,
        ];
      }
      _buildFast();
      notifyListeners();
    } catch (_) {
    } finally {
      _fastBusy = false;
    }
  }

  void _buildFast() {
    if (!fastOn || candles.length < 2) {
      fastR = null;
      return;
    }
    final lists = <List<(PastSignal, int)>>[];
    for (final f in fastFrames) {
      final d = _fastData[f], sg = _fastSig[f];
      if (d == null || sg == null) continue;
      lists.add(
        mapSignals(
          sg,
          d.$1,
          f,
          candles,
          allowLast: (mtfMinutes[f] ?? 0) < (mtfMinutes[tf] ?? 0),
        ),
      );
    }
    fastR = fastResult(mergeSignals(lists));
  }

  IndHealth? get fastHealth {
    final r = fastR;
    if (!fastOn || r == null || candles.isEmpty) return null;
    final done = r.signals.where((s) => s.result != 0).toList();
    final w = done.where((s) => s.result > 0).length;
    final tot = done.fold(
      0.0,
      (a, s) =>
          a +
          (s.result == 2
              ? 1.5
              : s.result == 1
              ? 0.5
              : -1.0),
    );
    return IndHealth(
      w,
      done.length,
      tot,
      candles.length,
      candles.last.time.difference(candles.first.time).inDays,
    );
  }

  AllResult? akR; // مؤشر AK: توصيات AAB في أعلى 15% حسب King (الأدق)
  /// أداء MTF الآن من إشاراته المغلقة على الشارت.
  IndHealth? get mtfHealth {
    final r = mtfR;
    if (!mtfOn || r == null || candles.isEmpty) return null;
    final done = r.signals.where((s) => s.result != 0).toList();
    final w = done.where((s) => s.result > 0).length;
    final tot = done.fold(
      0.0,
      (a, s) =>
          a +
          (s.result == 2
              ? 1.5
              : s.result == 1
              ? 0.5
              : -1.0),
    );
    return IndHealth(
      w,
      done.length,
      tot,
      candles.length,
      candles.last.time.difference(candles.first.time).inDays,
    );
  }

  IndHealth? get voteHealth {
    final r = voteR;
    if (r == null || candles.isEmpty) return null;
    final done = r.signals.where((s) => s.result != 0).toList();
    final w = done.where((s) => s.result > 0).length;
    final tot = done.fold(
      0.0,
      (a, s) =>
          a +
          (s.result == 2
              ? 1.5
              : s.result == 1
              ? 0.5
              : -1.0),
    );
    return IndHealth(
      w,
      done.length,
      tot,
      candles.length,
      candles.last.time.difference(candles.first.time).inDays,
    );
  }

  IndHealth? get fzHealth {
    final r = fzR;
    if (r == null || candles.isEmpty) return null;
    final done = r.res.signals.where((s) => s.result != 0).toList();
    final w = done.where((s) => s.result > 0).length;
    final tot = done.fold(
      0.0,
      (a, s) =>
          a +
          (s.result == 2
              ? 1.5
              : s.result == 1
              ? 0.5
              : -1.0),
    );
    return IndHealth(
      w,
      done.length,
      tot,
      candles.length,
      candles.last.time.difference(candles.first.time).inDays,
    );
  }

  IndHealth? get akHealth => _aiH(15, 2);
  IndHealth? _tH(int k) => 4 + k < aiHealth.length ? aiHealth[4 + k] : null;
  IndHealth? get alkaHealthNow => _tH(0) ?? alkaHealth;
  IndHealth? get allHealthNow => _tH(1) ?? allHealth;
  IndHealth? get kmHealthNow => _tH(2) ?? kmHealth;
  IndHealth? get stHealthNow => _tH(3) ?? stHealth;
  Forecast? _fcRaw;
  List<IndHealth?> aiHealth = const []; // [SM 30، SM 15، AAB 30، AAB 15]
  IndHealth? _aiH(int top, int base) => top == 0
      ? null
      : (base + (top == 15 ? 1 : 0) < aiHealth.length
            ? aiHealth[base + (top == 15 ? 1 : 0)]
            : null);
  IndHealth? get smHealthNow => smAi == 0 ? smHealth : _aiH(smAi, 0);
  IndHealth? get aabHealthNow => aabAi == 0 ? aabHealth : _aiH(aabAi, 2);
  bool kingNearOnly = false;

  /// ثبات الإشارات: صفقة ظهرت مرة (على شمعة مغلقة) تبقى ولا تختفي عند تحديث الشموع،
  /// حتى لو تحرّكت درجة الذكاء قليلاً حول الحد. المفتاح: وقت الشمعة + الاتجاه.
  final Map<String, Set<String>> _sticky = {};
  final _mem = SignalMemory();
  bool Function(int, int) _keep(String name) {
    final set = _sticky.putIfAbsent(name, () => <String>{});
    final c = candles;
    return (i, d) =>
        i >= 0 &&
        i < c.length &&
        set.contains('${c[i].time.millisecondsSinceEpoch}|$d');
  }

  void _remember(String name, List<PastSignal>? l) {
    if (l == null) return;
    final set = _sticky.putIfAbsent(name, () => <String>{});
    for (final x in l) {
      if (x.i >= 0 && x.i < candles.length - 1)
        set.add('${candles[x.i].time.millisecondsSinceEpoch}|${x.dir}');
    }
  } // King: دخول قريب فقط (< 0.75 ATR من قاع/قمة آخر 5 شموع)

  StResult? stR; // مؤشر ST (إشارات Mp عالية الثقة حسب النموذج المتعلّم)
  AllResult? dmR; // مؤشر DM (خاص بالذهب: Mp مع الترند اليومي في السوق الهادئ)
  List<Candle>? daily; // شموع يومية (للوحة الاتجاهات و DM)
  Forecast? _fAll; // إشارات AAB بهدف Alka (لـ DM المستقل)
  Map<String, int> board =
      {}; // لوحة الاتجاهات (مثل DTC): 1h / 4h / 1d → +1 صاعد ، -1 هابط
  DateTime? _boardAt;
  List<IndHealth?> kingHealth =
      const []; // King: [15,30,50,70] × [عادي، دخول قريب]
  IndHealth? get kingHealthNow {
    final ti = const [15, 30, 50, 70].indexOf(kingTop);
    final q = (ti < 0 ? 1 : ti) * 2 + (kingNearOnly ? 1 : 0);
    return q < kingHealth.length ? kingHealth[q] : null;
  }

  IndHealth? aabHealth,
      alkaHealth,
      allHealth,
      zeroHealth,
      mpHealth,
      smHealth,
      kmHealth,
      dmHealth,
      stHealth; // أداء المؤشرات على هذا السوق والفريم (آخر 5000 شمعة)
  bool healthLoading = false;
  final _healthCache = <String, (List<IndHealth>, DateTime)>{};
  bool loading = false;
  String? error;
  DateTime? lastUpdate;
  int tick = 0; // increments whenever candles/signal changed

  // live feed state
  String liveStatus = 'off'; // off | connecting | live | poll | error
  String liveSource = '';
  DateTime? lastTickAt;
  bool _dirty = false;

  bool aiLoading = false;
  String? aiError;
  Direction? _aiDir;
  DateTime? _aiAt;

  List<NewsItem> news = [];
  bool newsLoading = false;
  String? newsError;

  Set<String> favorites = {};

  Timer? _timer, _newsTimer, _uiTimer;
  bool _busy = false;
  int _gen = 0; // guards against stale responses after symbol/tf change

  static const timeframes = ['1m', '5m', '15m', '30m', '1h', '4h', '1d'];

  /// يزيد مع كل سعر لحظي — الشارت يعيد الرسم فوراً بدون انتظار التحليل.
  final liveTick = ValueNotifier<int>(0);
  bool _analyzing = false, _again = false;

  AppState() {
    _feed = LiveFeed(
      onTick: _onTick,
      onStatus: _onLiveStatus,
      onCandle: _onCandle,
    );
  }

  Future<void> init() async {
    settings = await AppSettings.load();
    settingsLoaded = true;
    final p = await SharedPreferences.getInstance();
    final savedKingTop = p.getInt('king_top') ?? 30;
    kingTop = const [15, 30, 50, 70].contains(savedKingTop) ? savedKingTop : 30;
    kingNearOnly = p.getBool('king_near_only') ?? false;
    favorites = (p.getStringList('favs') ?? []).toSet();
    symbol = symbolByCode(p.getString('symbol') ?? allSymbols.first.code);
    tf = p.getString('tf') ?? '5m';
    notifyListeners();
    if (settings.hasTwelve || settings.hasTiingo) {
      await refresh();
      _feed.start(symbol, settings, tf: tf);
    } else {
      tab = 4; // go to settings so the user can add keys
      notifyListeners();
    }
    _startTimers();
    loadNews();
  }

  void _startTimers() {
    _timer?.cancel();
    _newsTimer?.cancel();
    _uiTimer?.cancel();
    _timer = Timer.periodic(
      Duration(seconds: settings.refreshSec.clamp(15, 600).toInt()),
      (_) => refresh(),
    );
    _newsTimer = Timer.periodic(const Duration(seconds: 90), (_) => loadNews());
    // re-analyse at most once per second while live ticks arrive
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_dirty) {
        _dirty = false;
        _analyzeAsync();
      }
    });
  }

  // ───────────── live ticks ─────────────
  void _onLiveStatus(String status, String source) {
    if (status == liveStatus && source == liveSource) return;
    liveStatus = status;
    liveSource = source;
    notifyListeners();
  }

  void _onTick(Tick t) {
    if (t.symbol != symbol.code || candles.isEmpty) return;
    lastTickAt = DateTime.now();
    final secs = MarketDataService.tfMinutes[tf]! * 60;
    final nowTs = t.time.millisecondsSinceEpoch ~/ 1000;
    final bucket = (nowTs ~/ secs) * secs;
    final last = candles.last;
    final p = t.price;
    if (bucket >= last.ts + secs) {
      candles.add(
        Candle(
          DateTime.fromMillisecondsSinceEpoch(bucket * 1000, isUtc: true),
          p,
          p,
          p,
          p,
        ),
      );
      if (candles.length > candleCount(tf) + 150) candles.removeAt(0);
    } else {
      candles[candles.length - 1] = Candle(
        last.time,
        last.open,
        math.max(last.high, p),
        math.min(last.low, p),
        p,
        last.volume,
        last.buyVol,
      );
    }
    liveTick.value++;
    _dirty = true;
  }

  /// شمعة كاملة لحظية من Binance (العملات الرقمية).
  void _onCandle(Candle k) {
    if (candles.isEmpty) return;
    lastTickAt = DateTime.now();
    final last = candles.last;
    if (k.ts == last.ts) {
      candles[candles.length - 1] = k;
    } else if (k.ts > last.ts) {
      candles.add(k);
      if (candles.length > candleCount(tf) + 150) candles.removeAt(0);
    } else {
      return;
    }
    liveTick.value++;
    _dirty = true;
  }

  /// يدمج بيانات الخادم مع الشموع اللحظية: الخادم قد يتأخر، فلا نعود بالشمعة للخلف.
  List<Candle> _mergeLive(List<Candle> rest) {
    if (rest.isEmpty || candles.isEmpty || lastTickAt == null) return rest;
    if (DateTime.now().difference(lastTickAt!).inMinutes >= 3) return rest;
    final lastRest = rest.last.ts;
    final live = candles.where((k) => k.ts >= lastRest).toList();
    if (live.isEmpty) return rest;
    final out = rest.where((k) => k.ts < live.first.ts).toList();
    for (final k in live) {
      final same = rest.lastIndexWhere((r) => r.ts == k.ts);
      if (same >= 0) {
        final r = rest[same];
        // نفس الشمعة: الأعلى/الأدنى من الاثنين، والإغلاق من السعر اللحظي الأحدث
        out.add(
          Candle(
            k.time,
            r.open,
            math.max(r.high, k.high),
            math.min(r.low, k.low),
            k.close,
            math.max(r.volume, k.volume),
            k.buyVol >= 0 ? k.buyVol : r.buyVol,
          ),
        );
      } else {
        out.add(k);
      }
    }
    final cap = candleCount(tf) + 150;
    return out.length > cap ? out.sublist(out.length - cap) : out;
  }

  void setChartFull(bool v) {
    chartFull = v;
    notifyListeners();
  }

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  Future<void> setSymbol(MarketSymbol s) async {
    symbol = s;
    _resetData();
    final p = await SharedPreferences.getInstance();
    await p.setString('symbol', s.code);
    notifyListeners();
    _feed.start(symbol, settings, tf: tf);
    await refresh();
  }

  Future<void> setTf(String t) async {
    tf = t;
    _resetData();
    final p = await SharedPreferences.getInstance();
    await p.setString('tf', t);
    notifyListeners();
    await refresh();
    _feed.start(
      symbol,
      settings,
      tf: tf,
    ); // بث شموع الإطار الجديد (العملات الرقمية)
  }

  void _resetData() {
    _gen++;
    _sticky.clear();
    _mem.clear();
    candles = [];
    htf = null;
    _htfAt = null;
    signal = null;
    forecast = null;
    _fcRaw = null;
    smView = null;
    akR = null;
    qR = null;
    alkaV = null;
    mpV = null;
    zeroV = null;
    starV = null;
    stV = null;
    kmV = null;
    allV = null;
    pqV = null;
    mtfR = null;
    _mtfData.clear();
    _mtfSig.clear();
    fastR = null;
    _fastData.clear();
    _fastSig.clear();
    _long = const [];
    algo = null;
    elgo = null;
    dResult = null;
    gfResult = null;
    loResult = null;
    quantumResult = null;
    trResult = null;
    an0Result = null;
    orFlowResult = null;
    alka = null;
    allR = null;
    zero = null;
    mpR = null;
    mp2R = null;
    primeR = null;
    fzR = null;
    voteR = null;
    smR = null;
    kmR = null;
    stR = null;
    starR = null;
    ltR = null;
    pqR = null;
    kingR = null;
    dmR = null;
    daily = null;
    board = {};
    _boardAt = null;
    _setHealth(_healthCache['${symbol.code}|$tf']?.$1);
    error = null;
    _aiDir = null;
    _aiAt = null;
    aiError = null;
    _dirty = false;
  }

  Future<void> toggleFavorite(String code) async {
    favorites.contains(code) ? favorites.remove(code) : favorites.add(code);
    final p = await SharedPreferences.getInstance();
    await p.setStringList('favs', favorites.toList());
    notifyListeners();
  }

  Future<void> saveSettings(AppSettings s) async {
    settings = s;
    await s.save();
    _startTimers();
    notifyListeners();
    _feed.start(symbol, settings, tf: tf);
    await refresh();
    loadNews();
  }

  /// التحليل الكامل في خيط منفصل (Isolate) حتى لا يتجمّد الشارت أثناءه.
  Future<void> _analyzeAsync() async {
    if (candles.isEmpty) return;
    if (_analyzing) {
      _again = true;
      return;
    }
    _analyzing = true;
    final gen = _gen;
    final snap = List<Candle>.of(candles);
    final h = htf == null ? null : List<Candle>.of(htf!);
    final s = settings, sym = symbol, cfg = EngineConfig.current;
    final rr1 = settings.rr1For(symbol.category), rr2 = settings.rr2;
    final alkaTp1 = settings.alkaTp1;
    final tf0 = tf;
    (
      TradeSignal,
      Forecast,
      AlgoResult,
      AlgoResult,
      AlkaResult,
      AllResult,
      ZeroResult,
      AllResult,
      Forecast,
      DResult,
      GfResult,
      LOResult,
      QuantumResult,
      TRResult,
      SmcResult,
      AN0Result,
      OrFlowResult,
    )
    res;
    try {
      res = await Isolate.run(
        () => _computeAll(
          snap,
          h,
          s,
          sym,
          cfg,
          rr1,
          rr2,
          alkaTp1,
          tf0,
          s.loEma50Filter,
        ),
      );
    } catch (_) {
      res = _computeAll(
        snap,
        h,
        s,
        sym,
        cfg,
        rr1,
        rr2,
        alkaTp1,
        tf0,
        s.loEma50Filter,
      ); // احتياط
    }
    _analyzing = false;
    if (gen != _gen) return;
    _apply(res);
    notifyListeners();
    if (_again) {
      _again = false;
      _analyzeAsync();
    }
  }

  @visibleForTesting
  void analyzeNow() => _analyze();

  void _analyze() {
    if (candles.isEmpty) return;
    _apply(
      _computeAll(
        candles,
        htf,
        settings,
        symbol,
        EngineConfig.current,
        settings.rr1For(symbol.category),
        settings.rr2,
        settings.alkaTp1,
        tf,
        settings.loEma50Filter,
      ),
    );
  }

  void _apply(
    (
      TradeSignal,
      Forecast,
      AlgoResult,
      AlgoResult,
      AlkaResult,
      AllResult,
      ZeroResult,
      AllResult,
      Forecast,
      DResult,
      GfResult,
      LOResult,
      QuantumResult,
      TRResult,
      SmcResult,
      AN0Result,
      OrFlowResult,
    )
    r,
  ) {
    final prev = signal;
    final (
      base,
      fc,
      al,
      eg,
      ak,
      all,
      z,
      mp,
      fAll,
      d,
      gf,
      lo,
      quantum,
      tr,
      smc,
      an0,
      orFlow,
    ) = r;
    _fAll = fAll;
    alka = ak;
    zero = z;
    mpR = mp;
    mp2R = combineMp2(
      candles,
      fAll.signals,
      fAll.pending,
      ak.signals,
      ak.pending,
      zero: z.signals,
      zeroPending: z.pending,
    );
    _rebuildStar();
    smR = buildSm(candles, mp, stars: starR);
    pqR = starR == null ? null : buildPq(mp, starR!, smR!, alka: ak.signals);
    kmR = buildKm(candles, smR!);
    stR = buildSt(candles, mp);
    fzR = candles.isEmpty
        ? null
        : buildFz(candles, mp, minStop: minStopFor(tf, candles.last.close));
    _rebuildKing();
    dmR = buildDm(candles, symbol, aab: fAll, alka: ak, zero: z, daily: daily);
    final primeBase = combineAll(
      candles,
      fAll.signals,
      fAll.pending,
      ak.signals,
      ak.pending,
      maxCandle: tf == '1h' ? 0.85 : 0.94,
      zero: z.signals,
      zeroPending: z.pending,
      tag: 'Prime',
    );
    primeR = combinePrimeAdaptive(
      tf,
      primeBase,
      dm: dmR!.signals,
      st: stR!.res.signals,
      sm: smR!.signals,
      km: kmR!.signals,
      dmPending: dmR!.pending,
      smPending: smR!.pending,
    );
    _rebuildLt();
    allR = all;
    _fcRaw = fc;
    _applyAi();
    _holdAll();
    qR = buildQ(candles, tf, th: qThreshold(symbol.category, tf));
    signal = _unify(base, fc);
    algo = al;
    elgo = eg;
    dResult = d;
    gfResult = gf;
    loResult = lo;
    quantumResult = quantum;
    trResult = tr;
    smcResult = smc;
    an0Result = an0;
    orFlowResult = orFlow;
    if (prev != null && prev.direction == signal!.direction) {
      signal!.aiVerdict = prev.aiVerdict;
      signal!.aiComment = prev.aiComment;
    }
    lastUpdate = DateTime.now();
    tick++;
    _maybeAi();
  }

  /// قرار واحد في كل التطبيق: الاتجاه والمستويات والأسباب من محرك التوصيات المقاس
  /// (forecast)، مع الإبقاء على طبقات الرسم (مناطق، فيبوناتشي، VWAP...) من المحرك القديم.
  TradeSignal _unify(TradeSignal b, Forecast f) {
    if (f.indicators.isEmpty) return b; // بيانات غير كافية
    final d = f.decision;
    final open = d.state == 1;
    final dir = !open
        ? Direction.neutral
        : d.dir > 0
        ? Direction.buy
        : Direction.sell;
    final ratio = d.total == 0 ? 0.0 : d.agree / d.total;
    final reasons = <String>[
      d.title,
      if (d.why.isNotEmpty) d.why,
      if (d.state == 2)
        'الدخول عند ${symbol.fmt(d.entry)} • الوقف ${symbol.fmt(d.sl)} • '
            'الهدف 1 ${symbol.fmt(d.tp1)} • الهدف 2 ${symbol.fmt(d.tp2)}',
      if (f.closed > 0)
        'دقة التوصيات على هذا الشارت: ${(f.winRate * 100).toStringAsFixed(0)}% '
            '(${f.wins} ربح / ${f.losses} خسارة)',
    ];
    final tp3 = open && !d.risk.isNaN
        ? d.entry + d.dir * d.risk * settings.rr3
        : 0.0;
    return TradeSignal(
      direction: dir,
      score: open ? d.dir * ratio * 100 : 0,
      price: b.price,
      entry: open ? d.entry : b.price,
      stopLoss: open ? d.sl : 0,
      tp1: open ? d.tp1 : 0,
      tp2: open ? d.tp2 : 0,
      tp3: tp3,
      atr: b.atr,
      votes: [
        for (final e in f.indicators)
          IndicatorVote(
            e.name,
            '${e.bias > 0
                ? 'صاعد'
                : e.bias < 0
                ? 'هابط'
                : 'محايد'}${e.fired ? ' • إشارة جديدة' : ''}',
            e.bias,
          ),
      ],
      patterns: b.patterns,
      reasons: reasons,
      htfTrend: b.htfTrend,
      time: b.time,
      grade: !open ? 'C' : (ratio >= 0.7 ? 'A' : 'B'),
      aligned: d.agree,
      killzone: b.killzone,
      zones: b.zones,
      marks: b.marks,
      ceLong: b.ceLong,
      ceShort: b.ceShort,
      equilibrium: b.equilibrium,
      poc: b.poc,
      vah: b.vah,
      val: b.val,
      fibs: b.fibs,
      fibUp: b.fibUp,
      vpBins: b.vpBins,
      vwap: b.vwap,
      keyLevels: b.keyLevels,
    );
  }

  /// تاريخ أطول للسوق الحالي (للمقارنة): 3000 شمعة بدل 300 حتى تكون النتائج موثوقة.
  /// لوحة الاتجاهات: اتجاه الساعة و4 ساعات واليومي لنفس السوق (تُحدّث كل 15 دقيقة).
  Future<void> _loadBoard() async {
    if (_boardAt != null && DateTime.now().difference(_boardAt!).inMinutes < 15)
      return;
    _boardAt = DateTime.now();
    final gen = _gen, sym = symbol;
    final out = <String, int>{};
    for (final t in const ['1h', '4h', '1d']) {
      try {
        final c = await _market.fetch(
          sym,
          t,
          settings,
          count: t == '1d' ? 400 : 120,
        );
        if (gen != _gen) return;
        out[t] = trendOf(c);
        if (t == '1d') {
          daily = c;
          _rebuildLt();
          if (_fAll != null && alka != null && zero != null) {
            dmR = buildDm(
              candles,
              symbol,
              aab: _fAll!,
              alka: alka!,
              zero: zero!,
              daily: c,
            );
            _rebuildStar();
            _rebuildKing();
            _holdAll();
          }
          _healthCache.remove(
            '${symbol.code}|$tf',
          ); // نعيد حساب صحة DM باليومي الصحيح
          _loadHealth(force: true);
        }
      } catch (_) {}
    }
    if (gen != _gen) return;
    board = out;
    notifyListeners();
  }

  Future<List<Candle>> fetchLong({int count = 3000}) =>
      _market.fetch(symbol, tf, settings, count: count);
  Future<List<Candle>> fetchFor(
    MarketSymbol s,
    String tf, {
    int count = 5000,
  }) => _market.fetch(s, tf, settings, count: count);

  /// LT يعمل على الشموع اليومية: على فريم 1D من شموع الشارت، وفي غيره من الشموع اليومية المحمّلة.
  void _rebuildLt() {
    final d = tf == '1d' ? candles : daily;
    ltR = d == null || d.length < 230 ? null : buildLt(d);
  }

  void _rebuildStar() {
    final mp = mpR;
    starR = mp == null ? null : buildStar(candles, mp, minStars: starMin);
  }

  /// أقل عدد نجوم يظهر في مؤشر النجوم (0 = كل إشارات Mp).
  void setKingTop(int v) {
    if (!const [15, 30, 50, 70].contains(v) || kingTop == v) return;
    kingTop = v;
    unawaited(_saveKingPreferences());
    _rebuildKing();
    _holdAll();
    notifyListeners();
  }

  void setKingNearOnly(bool v) {
    if (kingNearOnly == v) return;
    kingNearOnly = v;
    unawaited(_saveKingPreferences());
    _rebuildKing();
    _holdAll();
    notifyListeners();
  }

  Future<void> _saveKingPreferences() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('king_top', kingTop);
    await p.setBool('king_near_only', kingNearOnly);
  }

  void _rebuildKing() {
    final mp = mpR;
    if (mp == null) return;
    final kn = 'King|$kingTop|$kingNearOnly';
    kingR = buildKing(
      candles,
      mp,
      top: kingTop,
      stars: starR,
      sm: smR,
      km: kmR,
      daily: daily,
      nearOnly: kingNearOnly,
      stick: _keep(kn),
    );
    _remember(kn, kingR?.res.signals);
    voteR = buildVote(mp, stars: starR, sm: smR, km: kmR, st: stR, king: kingR);
    _applyAi();
  }

  /// فلتر الذكاء (King) على SM و AAB حسب اختيار المستخدم.
  void _applyAi() {
    final e = kingR?.eval;
    smView = smR == null ? null : kingFilter(smR!, e, smAi, keep: _keep('SM'));
    forecast = _fcRaw == null
        ? null
        : kingFilterForecast(_fcRaw!, e, aabAi, keep: _keep('AAB'));
    final f0 = _fcRaw;
    akR = f0 == null || e == null
        ? null
        : kingFilter(
            AllResult(
              f0.signals,
              List.filled(f0.signals.length, 'AAB'),
              f0.pending,
              List.filled(f0.pending.length, 'AAB'),
              'AK',
            ),
            e,
            15,
            keep: _keep('AK'),
          );
    _remember('AK', akR?.signals);
    _remember('SM', smView?.signals);
    _remember('AAB', forecast?.signals);
  }

  /// نسخ العرض بفهم التوقيت (فلتر King أعلى 30%) مع ثبات الإشارات.
  void _buildViews() {
    final e = kingR?.eval;
    AllResult f(String name, AllResult r, {StarResult? stars, int top = 30}) {
      // النجوم و PQ: الإشارة بنجمتين فأكثر يكفيها أعلى 30% من King، وغيرها تحتاج أعلى 15%
      final v = stars == null
          ? kingFilter(r, e, top, keep: _keep('$name|v'))
          : kingFilter(
              r,
              e,
              15,
              keep: _keep('$name|v'),
              wideTop: 30,
              wide: (i, d) => stars.of(i, d) >= 2,
            );
      final g = _mem.gateAll('$name|v', candles, v);
      _remember('$name|v', g.signals);
      return g;
    }

    final ak = alka;
    if (ak != null) {
      final v = f(
        'Alka',
        AllResult(
          ak.signals,
          List.filled(ak.signals.length, 'Alka'),
          ak.pending,
          List.filled(ak.pending.length, 'Alka'),
          'Alka',
        ),
      );
      alkaV = AlkaResult(v.signals, v.pending);
    } else {
      alkaV = null;
    }
    final sr = starR;
    starV = sr == null
        ? null
        : StarResult(
            f('نجوم|$starMin', sr.res, stars: sr),
            sr.stars,
            sr.hot,
            sr.held,
            sr.near,
          );
    pqV = pqR == null || sr == null ? null : f('PQ', pqR!, stars: sr);
    final tr = stR;
    stV = tr == null ? null : StResult(f('ST', tr.res), tr.conf);
    kmV = kmR == null ? null : f('KM', kmR!);
    allV = allR == null ? null : f('ALL', allR!);
    // Mp و 0.1: فلتر الذكاء (King أعلى 50%) — يحافظ على نصف الإشارات. اختبار: Mp 55.2→57.0% • 0.1 51.4→52.4%
    mpV = mpR == null ? null : f('Mp', mpR!, top: 50);
    mp2V = mp2R == null ? null : f('Mp2', mp2R!, top: 50);
    primeV = primeR == null ? null : f('Prime', primeR!, top: 50);
    final z = zero;
    if (z != null) {
      final v = f(
        '0.1',
        AllResult(
          z.signals,
          List.filled(z.signals.length, '0.1'),
          z.pending,
          List.filled(z.pending.length, '0.1'),
          '0.1',
        ),
        top: 50,
      );
      zeroV = ZeroResult(v.signals, v.pending);
    } else {
      zeroV = null;
    }
  }

  /// كل إشارة ظهرت على شمعة مغلقة تبقى ظاهرة (لا تظهر ثم تختفي).
  void _holdAll() {
    final c = candles;
    if (c.length < 3) return;
    if (mpR != null) mpR = _mem.hold('Mp', c, mpR!);
    if (mp2R != null) mp2R = _mem.hold('Mp2', c, mp2R!);
    if (primeR != null) primeR = _mem.hold('Prime', c, primeR!);
    if (allR != null) allR = _mem.hold('ALL', c, allR!);
    if (kmR != null) kmR = _mem.hold('KM', c, kmR!);
    if (pqR != null) pqR = _mem.hold('PQ', c, pqR!);
    if (dmR != null) dmR = _mem.hold('DM', c, dmR!);
    if (smView != null) smView = _mem.hold('SM', c, smView!);
    if (akR != null) akR = _mem.hold('AK', c, akR!);
    final sr = starR;
    if (sr != null)
      starR = StarResult(
        _mem.hold('نجوم|$starMin', c, sr.res),
        sr.stars,
        sr.hot,
        sr.held,
        sr.near,
      );
    final tr = stR;
    if (tr != null) stR = StResult(_mem.hold('ST', c, tr.res), tr.conf);
    final kr = kingR;
    if (kr != null)
      kingR = KingResult(
        _mem.hold('King|$kingTop|$kingNearOnly', c, kr.res),
        kr.conf,
        kr.eval,
      );
    final vr = voteR;
    if (vr != null) voteR = _mem.hold('VOTE', c, vr);
    final fz = fzR;
    if (fz != null) fzR = FzResult(fz.zones, _mem.hold('FZ', c, fz.res));
    if (forecast != null) forecast = _mem.holdForecast('AAB', c, forecast!);
    _buildViews();
    _buildMtf();
    if (mtfOn) unawaited(_refreshMtf());
    _buildFast();
    if (fastOn) unawaited(_refreshFast());
    final ak = alka;
    if (ak != null) {
      final (s, p) = _mem.holdList('Alka', c, ak.signals, ak.pending);
      if (!identical(s, ak.signals)) alka = AlkaResult(s, p);
    }
    final zr = zero;
    if (zr != null) {
      final (s, p) = _mem.holdList('0.1', c, zr.signals, zr.pending);
      if (!identical(s, zr.signals)) zero = ZeroResult(s, p);
    }
  }

  void setStarMin(int v) {
    starMin = v;
    _rebuildStar();
    notifyListeners();
  }

  /// خيار المحرك (مطفأ افتراضياً): إشارات إضافية في نفس الاتجاه.
  Future<void> setEngineOptions({bool? extraSameDir}) async {
    if (extraSameDir != null) settings.extraSameDir = extraSameDir;
    await settings.save();
    notifyListeners();
    _analyzeAsync();
  }

  void _setHealth(List<IndHealth>? h) {
    IndHealth? at(int i) => h != null && i < h.length ? h[i] : null;
    aabHealth = at(0);
    alkaHealth = at(1);
    allHealth = at(2);
    zeroHealth = at(3);
    mpHealth = at(4);
    smHealth = at(5);
    kmHealth = at(6);
    dmHealth = at(7);
    stHealth = at(8);
    kingHealth = [for (var q = 0; q < 8; q++) at(9 + q)];
    aiHealth = [for (var q = 0; q < 8; q++) at(17 + q)];
  }

  /// صحة AAB و Alka على هذا السوق (تُحسب في الخلفية وتُحفظ ساعتين).
  Future<void> _loadHealth({bool force = false}) async {
    final key = '${symbol.code}|$tf';
    final hit = _healthCache[key];
    if (!force &&
        hit != null &&
        DateTime.now().difference(hit.$2).inHours < 2) {
      _setHealth(hit.$1);
      return;
    }
    if (healthLoading) return;
    healthLoading = true;
    final gen = _gen;
    try {
      var c = candles;
      try {
        final h = await fetchLong(count: 5000);
        if (h.length > c.length) c = h;
      } catch (_) {}
      if (gen != _gen || c.length < 300) return;
      final data = List<Candle>.of(c), sym = symbol;
      List<IndHealth> r;
      try {
        final dd = daily == null ? null : List<Candle>.of(daily!);
        r = await Isolate.run(() => computeHealth(data, sym, daily: dd));
      } catch (_) {
        r = computeHealth(data, sym, daily: daily);
      }
      if (gen != _gen) return;
      _healthCache[key] = (r, DateTime.now());
      _setHealth(r);
    } finally {
      healthLoading = false;
      if (gen == _gen) notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (_busy) return;
    if (!settings.hasTwelve && !settings.hasTiingo) return;
    _busy = true;
    final gen = _gen;
    loading = candles.isEmpty;
    notifyListeners();
    try {
      // الفريمات الصغيرة: 600 شمعة بدل 300 حتى تظهر إشارات أكثر (300 دقيقة = 5 ساعات فقط)
      final want = mtfOn ? mtfCount(tf, candleCount(tf)) : candleCount(tf);
      final data0 = await _market.fetch(symbol, tf, settings, count: want);
      if (gen != _gen) return;
      _long = data0;
      final data = data0.length > candleCount(tf)
          ? data0.sublist(data0.length - candleCount(tf))
          : data0;
      candles = _mergeLive(data);
      liveTick.value++;
      final stale =
          _htfAt == null || DateTime.now().difference(_htfAt!).inMinutes >= 5;
      if (stale) {
        try {
          final h = await _market.fetch(
            symbol,
            MarketDataService.higherTf[tf]!,
            settings,
            count: 120,
          );
          if (gen != _gen) return;
          htf = h;
          _htfAt = DateTime.now();
        } catch (_) {
          // higher timeframe is optional
        }
      }
      _analyze();
      error = null;
      _loadHealth();
      _loadBoard();
    } catch (e) {
      if (gen == _gen) error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _busy = false;
      loading = false;
      notifyListeners();
    }
  }

  void _maybeAi() {
    final s = signal;
    if (s == null || !settings.useAi || !settings.hasGemini) return;
    if (s.direction == Direction.neutral || aiLoading) return;
    final fresh =
        _aiAt != null &&
        DateTime.now().difference(_aiAt!).inMinutes < 3 &&
        _aiDir == s.direction;
    if (fresh) return;
    aiLoading = true;
    aiError = null;
    final gen = _gen;
    _gemini
        .review(symbol, tf, s, settings)
        .then((r) {
          if (gen != _gen) return;
          s.aiVerdict = r.verdict;
          s.aiComment = r.comment;
          _aiDir = s.direction;
          _aiAt = DateTime.now();
        })
        .catchError((e) {
          aiError = e.toString().replaceFirst('Exception: ', '');
        })
        .whenComplete(() {
          aiLoading = false;
          notifyListeners();
        });
  }

  Future<void> loadNews() async {
    if (newsLoading) return;
    newsLoading = true;
    notifyListeners();
    try {
      final n = await _newsSvc.fetch(tiingoKey: settings.tiingoKey);
      if (n.isNotEmpty) news = n;
      newsError = n.isEmpty && news.isEmpty ? 'تعذر تحميل الأخبار' : null;
    } catch (e) {
      newsError = e.toString();
    } finally {
      newsLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _feed.stop();
    _timer?.cancel();
    _newsTimer?.cancel();
    _uiTimer?.cancel();
    liveTick.dispose();
    super.dispose();
  }
}

/// كل الحسابات الثقيلة (تعمل داخل Isolate): المحرك القديم، محرك التوصيات، و AAB Algo/Elgo.
(
  TradeSignal,
  Forecast,
  AlgoResult,
  AlgoResult,
  AlkaResult,
  AllResult,
  ZeroResult,
  AllResult,
  Forecast,
  DResult,
  GfResult,
  LOResult,
  QuantumResult,
  TRResult,
  SmcResult,
  AN0Result,
  OrFlowResult,
)
_computeAll(
  List<Candle> c,
  List<Candle>? htf,
  AppSettings s,
  MarketSymbol sym,
  EngineConfig cfg,
  double rr1,
  double rr2,
  double alkaTp1,
  String tf,
  bool loEma50Filter,
) {
  // 1m و5m: إشارات الوقف القريب جداً تُحذف (السبريد يأكلها)
  final ms = c.isEmpty ? 0.0 : minStopFor(tf, c.last.close);
  final base = SignalEngine.analyze(c, htf: htf, s: s, sym: sym, cfg: cfg);
  final hist = c.length; // الإشارات على كل الشموع المحمّلة (300 أو 600)
  final fc = wideForecast(
    buildForecast(c, rr1: rr1, rr2: rr2, history: hist),
    ms,
  );
  final al = aabAlgo(c, sens: 2.0, withPanel: false);
  final eg = aabAlgo(c, sens: 2.5, withPanel: false);
  final d = buildD(c);
  final gf = buildGf(c);
  final lo = buildLo(c, useEma50Filter: loEma50Filter);
  final quantum = buildQuantum(c, htf: htf);
  final tr = buildTR(c);
  final smc = buildSmc(c);
  final an0 = buildAN0(c);
  final orFlow = buildOrFlow(c);
  final ak = wideAlka(
    buildAlka(c, rr1: alkaTp1, rr2: rr2, sym: sym, history: hist),
    ms,
  );
  // ALL و Mp (وما بُني عليها: النجوم، ST، SM، King): AAB بالإعداد الأصلي الذي تدرّبت عليه النماذج
  final fAll = wideForecast(
    buildForecast(c, rr1: alkaTp1, rr2: rr2, history: hist),
    ms,
  );
  final all = combineAll(c, fAll.signals, fAll.pending, ak.signals, ak.pending);
  final z = wideZero(
    buildZeroOne(c, rr1: alkaTp1, rr2: rr2, sym: sym, history: hist),
    ms,
  );
  // Mp: ALL + 0.1 (إشارات 0.1 بدون فلتر الشمعة الصغيرة ولها الأولوية)
  var mp = combineAll(
    c,
    fAll.signals,
    fAll.pending,
    ak.signals,
    ak.pending,
    zero: z.signals,
    zeroPending: z.pending,
    tag: 'Mp',
  );
  if (s.extraSameDir) mp = _withExtras(c, mp, sym, alkaTp1, rr2, hist);
  return (
    base,
    fc,
    al,
    eg,
    ak,
    all,
    z,
    mp,
    fAll,
    d,
    gf,
    lo,
    quantum,
    tr,
    smc,
    an0,
    orFlow,
  );
}

/// إشارات إضافية في نفس اتجاه الصفقة المفتوحة، بعد أن تحقق TP1 (فتصبح الأولى بلا خطر).
/// صفقة إضافية واحدة في كل مرة. مقاس على الذهب: صفقات أكثر ~17% بنفس الدقة تقريباً، وربح أكثر ~13-18%.
AllResult _withExtras(
  List<Candle> c,
  AllResult mp,
  MarketSymbol sym,
  double rr1,
  double rr2,
  int hist,
) {
  final n = c.length;
  final fo = buildForecast(c, rr1: rr1, rr2: rr2, history: hist, overlap: true);
  final ko = buildAlka(
    c,
    rr1: rr1,
    rr2: rr2,
    sym: sym,
    history: hist,
    overlap: true,
  );
  final zo = buildZeroOne(
    c,
    rr1: rr1,
    rr2: rr2,
    sym: sym,
    history: hist,
    overlap: true,
  );
  final at = atr(c, 14);
  bool small(int i) {
    final a = at[i].isNaN ? (c[i].high - c[i].low) : at[i];
    return a > 0 && (c[i].high - c[i].low) / a <= 0.94;
  }

  final cands = <(PastSignal, String)>[
    for (final x in zo.signals) (x, '0.1'),
    for (final x in fo.signals)
      if (small(x.i)) (x, 'AAB'),
    for (final x in ko.signals)
      if (small(x.i)) (x, 'Alka'),
  ]..sort((a, b) => a.$1.i.compareTo(b.$1.i));
  final mainI = {for (final x in mp.signals) x.i};
  final extras = <(PastSignal, String)>[];
  var busy = -1;
  for (final s0 in mp.signals) {
    final end = s0.exitI < 0 ? n - 1 : s0.exitI;
    var tp1 = -1;
    for (var q = s0.i + 1; q <= end; q++) {
      if (s0.dir > 0 ? c[q].high >= s0.tp1 : c[q].low <= s0.tp1) {
        tp1 = q;
        break;
      }
    }
    if (tp1 < 0) continue;
    for (final (x, src) in cands) {
      if (x.i < tp1 ||
          x.i > end ||
          x.dir != s0.dir ||
          x.i <= busy ||
          mainI.contains(x.i))
        continue;
      extras.add((x, src));
      busy = x.exitI < 0 ? n : x.exitI;
    }
  }
  if (extras.isEmpty) return mp;
  final all = <(PastSignal, String)>[
    for (final (q, x) in mp.signals.indexed) (x, mp.sources[q]),
    ...extras,
  ]..sort((a, b) => a.$1.i.compareTo(b.$1.i));
  return AllResult(
    [for (final x in all) x.$1],
    [for (final x in all) x.$2],
    mp.pending,
    mp.pendingSrc,
    mp.tag,
    {for (final e in extras) e.$1.i},
  );
}

/// King لفريم آخر في Isolate (دالة على مستوى الملف حتى لا تُرسل حالة التطبيق).
Future<List<(PastSignal, int)>> _kingIso(
  List<Candle> c,
  MarketSymbol sym,
  String f,
  List<Candle>? dd,
  double a1,
  double r2, {
  int top = 30,
}) async {
  try {
    return await Isolate.run(
      () =>
          kingSignalsFor(c, sym, f, daily: dd, alkaTp1: a1, rr2: r2, top: top),
    );
  } catch (_) {
    return kingSignalsFor(c, sym, f, daily: dd, alkaTp1: a1, rr2: r2, top: top);
  }
}
