import 'dart:convert';
import 'dart:isolate';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../analysis/trend_zone.dart';
import '../analysis/all_indicator.dart';
import '../analysis/aor_indicator.dart';
import '../analysis/am_indicator.dart';
import '../analysis/epro_indicator.dart';
import '../analysis/nova_indicator.dart';
import '../analysis/edge_core_indicator.dart';

import 'package:provider/provider.dart';

import '../analysis/benchmark.dart';
import '../analysis/chart_reader.dart';
import '../analysis/forecast.dart';
import '../analysis/health.dart';
import '../analysis/rsi_grade.dart';
import '../analysis/trade_check.dart';
import '../analysis/tp_indicator.dart';
import '../analysis/lt_indicator.dart';
import '../widgets/z_widgets.dart';
import '../widgets/za_widgets.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'lot_calc.dart';
import '../widgets/common.dart';
import '../widgets/native_chart.dart';

/// طبقات البداية في اختبارات لقطات الشاشة فقط.
ChartLayers? debugChartLayers;

class ChartScreen extends StatefulWidget {
  const ChartScreen({super.key});
  @override
  State<ChartScreen> createState() => _ChartScreenState();
}

class _ChartScreenState extends State<ChartScreen> {
  final layers = debugChartLayers ?? ChartLayers();
  bool full = false; // وضع الشاشة الكاملة للشارت
  bool _wasLand = false;

  /// قلب الشاشة: أفقي (الشارت فقط) أو العودة للوضع العمودي.
  Future<void> _rotate(bool landscape) async {
    HapticFeedback.mediumImpact();
    if (landscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      // بعد العودة: نسمح بالدوران التلقائي مرة أخرى
      Future.delayed(
        const Duration(seconds: 2),
        () => SystemChrome.setPreferredOrientations(const []),
      );
    }
  }

  // ── حفظ آخر مؤشرات مستخدمة: عند فتح التطبيق يظهر الشارت كما تركه المستخدم (أول مرة: فاضي)
  String _savedLayers = '';
  bool _layersLoaded = false;

  @override
  void initState() {
    super.initState();
    if (debugChartLayers == null) _loadLayers();
  }

  Future<void> _loadLayers() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('chart_layers_v1');
      if (raw != null && mounted) {
        setState(
          () => layers.fromJson(jsonDecode(raw) as Map<String, dynamic>),
        );
        _savedLayers = raw;
        final st = context.read<AppState>();
        if (layers.mtf) st.setMtf(true);
        if (layers.fast) st.setFast(true);
      }
    } catch (_) {}
    _layersLoaded = true;
  }

  void _saveLayersIfChanged() {
    if (!_layersLoaded) return;
    final raw = jsonEncode(layers.toJson());
    if (raw == _savedLayers) return;
    _savedLayers = raw;
    SharedPreferences.getInstance()
        .then((p) => p.setString('chart_layers_v1', raw))
        .catchError((_) => true);
  }

  int? sel; // الشمعة المختارة بالضغط المطوّل
  bool why = false; // إظهار سبب القرار في الشريط السفلي
  final forceShow = <String>{}; // مؤشرات طلب المستخدم إظهارها رغم أنها 🔴

  void _showReading(AppState st, {int? upto}) {
    final r = readChart(
      st.candles,
      st.symbol,
      upto: upto,
      htf: upto == null ? st.htf : null,
    );
    final when = upto == null
        ? 'الآن'
        : 'كما كان عند شمعة ${_hm(st.candles[upto].time)}';
    Color bc(int b) =>
        b > 0 ? AppColors.up : (b < 0 ? AppColors.down : AppColors.muted);
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, ctl) => ListView(
          controller: ctl,
          padding: const EdgeInsets.all(14),
          children: [
            Text(
              '🧠 قراءة الشارت ($when)',
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bc(r.bias).withOpacity(0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: bc(r.bias).withOpacity(0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.verdict,
                    style: TextStyle(
                      color: bc(r.bias),
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final sc in r.scenarios)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        sc,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (upto == null && st.forecast != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.accent.withOpacity(0.6)),
                ),
                child: Text(
                  '🎯 قرار التوصيات (المحرك المُقاس): ${st.forecast!.decision.title}\n'
                  'القراءة أعلاه تشرح من يسيطر الآن، أما الدخول فيكون فقط عند اكتمال شروط التوصية.',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            for (final sec in r.sections)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border(
                    right: BorderSide(color: bc(sec.bias), width: 3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${sec.icon} ${sec.title}',
                          style: const TextStyle(
                            color: AppColors.text,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          sec.bias > 0
                              ? '▲ للمشترين'
                              : sec.bias < 0
                              ? '▼ للبائعين'
                              : '— محايد',
                          style: TextStyle(
                            color: bc(sec.bias),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final l in sec.lines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $l',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const Text(
              'القراءة تستخدم فقط الشموع حتى اللحظة المختارة — لا تنظر للمستقبل. '
              'هي فهم للوضع الحالي واحتمالاته، وليست ضماناً لما سيحدث.',
              style: TextStyle(color: AppColors.muted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  /// المقارنة على تاريخ طويل (3000 شمعة) في خيط منفصل.
  Future<(List<Candle>, List<BenchRow>, bool)> _benchData(AppState st) async {
    var c = st.candles;
    var long = false;
    try {
      final h = await st.fetchLong();
      if (h.length > c.length) {
        c = h;
        long = true;
      }
    } catch (_) {
      // نكمل بالشموع الموجودة
    }
    final sym = st.symbol;
    final data = c;
    List<BenchRow> rows;
    try {
      final dd = st.daily == null ? null : List<Candle>.of(st.daily!);
      rows = await Isolate.run(() => benchmark(data, sym: sym, daily: dd));
    } catch (_) {
      rows = benchmark(data, sym: sym, daily: st.daily);
    }
    // الموثوق أولاً (20 صفقة فأكثر) حسب الدقة، ثم العينات الصغيرة
    const minTrades = 20;
    rows.sort((a, b) {
      final ra = a.trades >= minTrades, rb = b.trades >= minTrades;
      if (ra != rb) return ra ? -1 : 1;
      if (!ra) return b.trades.compareTo(a.trades);
      final c1 = b.winRate.compareTo(a.winRate);
      return c1 != 0 ? c1 : b.avgR.compareTo(a.avgR);
    });
    return (data, rows, long);
  }

  void _showBench(AppState st) {
    final future = _benchData(st);
    final title =
        '🏆 مقارنة مع 22 مؤشراً من TradingView — ${st.symbol.code} ${st.tf}';
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (_, ctl) => FutureBuilder<(List<Candle>, List<BenchRow>, bool)>(
          future: future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return ListView(
                controller: ctl,
                padding: const EdgeInsets.all(14),
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 40),
                  const Center(child: CircularProgressIndicator()),
                  const SizedBox(height: 14),
                  const Center(
                    child: Text(
                      'جاري جلب تاريخ أطول (3000 شمعة) وحساب 24 مؤشراً…',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                ],
              );
            }
            final (c, rows, long) = snap.data!;
            final days = c.isEmpty
                ? 0
                : c.last.time.difference(c.first.time).inDays;
            final reliable = rows.where((r) => r.trades >= 20).length;
            return ListView(
              controller: ctl,
              padding: const EdgeInsets.all(14),
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'على آخر ${c.length} شمعة (حوالي $days يوم)${long ? '' : ' — تعذر جلب تاريخ أطول'}. '
                  'كل المؤشرات بإعداداتها الافتراضية وبنفس الدخول والوقف والهدف (1R ثم 2R) — مقارنة عادلة. '
                  'الدقة = وصول الهدف الأول قبل الوقف. الترتيب للمؤشرات التي لها 20 صفقة فأكثر. '
                  'تنبيه: مع أقل من 100 صفقة، فرق أقل من 8% بين مؤشرين غالباً صدفة، والترتيب يتغير من شهر لآخر.',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
                if (reliable < 3)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      '⚠️ صفقات قليلة على هذا الشارت — جرّب فريماً أصغر للحصول على عينة أكبر.',
                      style: TextStyle(color: AppColors.gold, fontSize: 11),
                    ),
                  ),
                const SizedBox(height: 10),
                for (var k = 0; k < rows.length; k++) _benchRow(k, rows[k]),
                const SizedBox(height: 6),
                const Text(
                  'على 25 سوقاً حقيقياً (فوركس، ذهب، فضة، بيتكوين، أسهم، مؤشرات، نفط) وبنفس الإدارة: '
                  'AAB الأول (54.8%، رابح في 23 من 25) و Alka الثاني (54.3%، رابح في 25 من 25 وأعلى ربح إجمالي)، '
                  'وبقية المؤشرات بين 47.6% و50.6%. ALL (دمج الاثنين + الشمعة الصغيرة): 57.2% بنفس الهدف.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 10,
                    height: 1.4,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _benchRow(int k, BenchRow r) {
    final small = r.trades < 20;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: r.ours ? AppColors.accent.withOpacity(0.18) : AppColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: r.ours ? AppColors.accent : AppColors.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text(
              small ? '–' : '${k + 1}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              r.name,
              style: TextStyle(
                color: small ? AppColors.muted : AppColors.text,
                fontSize: 13,
                fontWeight: r.ours ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          if (small)
            Container(
              margin: const EdgeInsetsDirectional.only(end: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.gold.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'عينة صغيرة',
                style: TextStyle(color: AppColors.gold, fontSize: 9),
              ),
            ),
          Text(
            r.trades == 0
                ? 'لا صفقات'
                : '${(r.winRate * 100).toStringAsFixed(0)}%',
            style: TextStyle(
              color: small
                  ? AppColors.muted
                  : r.winRate >= 0.5
                  ? AppColors.up
                  : AppColors.down,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              '${r.trades} صفقة • ${r.avgR >= 0 ? '+' : ''}${r.avgR.toStringAsFixed(2)}R',
              textAlign: TextAlign.end,
              style: TextStyle(
                color: r.avgR > 0 && !small ? AppColors.up : AppColors.muted,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _hm(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')} '
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Widget _candlePanel(AppState st, int i) {
    final lines = explainCandle(st.candles, i, st.symbol);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 170),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      color: AppColors.card,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '🕯️ شرح شمعة ${_hm(st.candles[i].time)}',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => _showReading(st, upto: i),
                  child: const Text(
                    '🧠 اقرأ الشارت عندها',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 11,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  l,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _seg(
    List<(String, String)> items,
    String value,
    void Function(String) on,
  ) => Container(
    margin: const EdgeInsetsDirectional.only(end: 6),
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (k, label) in items)
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => on(k)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: value == k ? AppColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: value == k ? AppColors.onAccent : AppColors.muted,
                  fontWeight: value == k ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _iconTool(
    IconData i,
    String tip,
    VoidCallback onTap, {
    bool primary = false,
    bool on = false,
    int? badge,
  }) => Tooltip(
    message: tip,
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 29,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 0.5),
            decoration: BoxDecoration(
              gradient: primary ? AppColors.goldGrad : null,
              color: primary
                  ? null
                  : (on ? AppColors.gold.withOpacity(0.18) : Colors.transparent),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              i,
              size: 17,
              color: primary
                  ? AppColors.onAccent
                  : (on ? AppColors.gold : AppColors.text.withOpacity(0.88)),
            ),
          ),
          if (badge != null && badge > 0)
            Positioned(
              top: 1,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge > 9 ? '9+' : '$badge',
                  style: const TextStyle(
                    color: AppColors.onAccent,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _activeIndicatorsBar(AppState st) {
    final active = _indicators(st).where((x) => x.on).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
      child: SizedBox(
        height: 28,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _showIndicators,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.gold.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.gold.withOpacity(0.55),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_rounded, size: 14, color: AppColors.gold),
                    const SizedBox(width: 3),
                    Text(
                      active.isEmpty ? 'المؤشرات' : 'المؤشرات (${active.length})',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.gold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final x in active) ...[
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(x.toggle),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.gold.withOpacity(0.45),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: x.health?.light == 'red'
                              ? AppColors.down
                              : AppColors.up,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        x.name,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tfItem(AppState st, String t) {
    final on = st.tf == t;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => st.setTf(t),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        alignment: Alignment.center,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          gradient: on ? AppColors.goldGrad : null,
          borderRadius: BorderRadius.circular(8),
          boxShadow: on
              ? [
                  BoxShadow(
                    color: AppColors.gold.withOpacity(0.35),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: Text(
          t.toUpperCase(),
          style: TextStyle(
            fontSize: 11.5,
            letterSpacing: 0.3,
            fontWeight: on ? FontWeight.w900 : FontWeight.w600,
            color: on ? AppColors.onAccent : AppColors.muted,
          ),
        ),
      ),
    );
  }

  /// كل مؤشراتنا بترتيب واحد (من الأدق للأعم) — للشريط وللوحة المؤشرات.
  List<
    ({
      String name,
      String emoji,
      String desc,
      IndHealth? health,
      bool on,
      VoidCallback toggle,
    })
  >
  _indicators(AppState st) => [
    (
      name: 'WA',
      emoji: '🌊',
      desc: 'WA (KAE): مؤشر الامتصاص والتمدد الحركي — ضغط الشمعة والسرعة الحركية المطبّعة بـ ATR مع فلتر ميل الاتجاه ومستويات SL / TP1 / TP2',
      health: null,
      on: layers.wa,
      toggle: () => layers.wa = !layers.wa,
    ),
    (
      name: 'AOR',
      emoji: '🧱',
      desc: 'AOR ثابت: هيكل داخلي ورئيسي + CHoCH + Equal Liquidity + فريم أعلى + Premium/Discount + OB/FVG مُفلتران',
      health: null,
      on: layers.aor,
      toggle: () => layers.aor = !layers.aor,
    ),
    (
      name: 'AM',
      emoji: '🎯',
      desc: 'AM: شمعة نطاق مرجعية + سحب طرف النطاق واسترداده + تأكيد CRT داخل منطقة العرض/الطلب',
      health: null,
      on: layers.am,
      toggle: () => layers.am = !layers.am,
    ),
    (
      name: 'EPRO',
      emoji: '📈',
      desc: 'متوسط متكيف على الإغلاق فقط؛ إشارات التداول ستكون في المؤشر الأساسي المبني عليه',
      health: null,
      on: layers.epro,
      toggle: () => layers.epro = !layers.epro,
    ),
    (
      name: 'HH',
      emoji: '〽️',
      desc: 'خط مركب واحد يجمع Zero-Lag v4 وVolatility v2 وPredictive v2؛ صاعد/هابط حسب توافق مؤشرين على الأقل',
      health: null,
      on: layers.hh,
      toggle: () => layers.hh = !layers.hh,
    ),
    (
      name: 'FR',
      emoji: '⚡',
      desc: 'خط واحد أسرع ومتكيّف؛ يحافظ على ألوانه السابقة نسبةً إلى EPRO، بلا أسهم أو رموز إشارات. شغّل EPRO للمقارنة.',
      health: null,
      on: layers.fr,
      toggle: () => layers.fr = !layers.fr,
    ),
    (
      name: 'WE',
      emoji: '〰️',
      desc: 'خط متحرك يتغير لونه بين الصعود والهبوط مع درجة توافق الزخم EPRO/FR/HH.',
      health: null,
      on: layers.we,
      toggle: () => layers.we = !layers.we,
    ),
    (
      name: 'SS',
      emoji: '🔺',
      desc: 'مؤشر إشارات بيع وشراء نظيفة بدون خطوط أو زحمة؛ يدمج إنتروبيا شانون مع قناة Hull وتأكيد تدفق فيشر لإظهار أسهم متوهجة متناوبة.',
      health: null,
      on: layers.ss,
      toggle: () => layers.ss = !layers.ss,
    ),
    (
      name: 'NX',
      emoji: '〰️',
      desc: 'موجة Garman-Klass المتحركة: شريط اتجاهي نقي بدون توهج مع بوابات ألماس على الانعطافات وعلامات BUY وSELL نظيفة.',
      health: null,
      on: layers.nx,
      toggle: () => layers.nx = !layers.nx,
    ),
    (
      name: 'W',
      emoji: '〰️',
      desc: 'خطان متحركان (أخضر سريع وأحمر بطيء) من HH وFR وEPRO؛ تقاطع الأخضر فوق الأحمر شراء وتحته بيع.',
      health: null,
      on: layers.w,
      toggle: () => layers.w = !layers.w,
    ),
    (
      name: 'T',
      emoji: '💧',
      desc: 'T (Liquidity Sweep): سحب مجمّعات السيولة الناضجة مع ارتداد وتوافق الاتجاه وكفاءة الحركة، مع وقف بنيوي وهدفين TP1 1.0R وTP2 2.0R.',
      health: null,
      on: layers.t,
      toggle: () => layers.t = !layers.t,
    ),
    (
      name: 'HX',
      emoji: '🔀',
      desc: 'خطان متحركان من HH وFR وEPRO (أخضر سريع وأحمر أساس): تقاطع الأخضر فوق الأحمر يطلق شراء، وتحته يطلق بيع.',
      health: null,
      on: layers.hx,
      toggle: () => layers.hx = !layers.hx,
    ),
    (
      name: 'IS',
      emoji: '〰️',
      desc: 'خطان متحركان (أخضر سريع + أحمر مرجعي) مبنيان من HH وFR وEPRO؛ تقاطع الأخضر فوق الأحمر صعود وتحته هبوط مع هامش ارتداد 0.06 ATR.',
      health: null,
      on: layers.isLine,
      toggle: () => layers.isLine = !layers.isLine,
    ),
    (
      name: 'GF',
      emoji: '🎯',
      desc: 'EPRO + HH + FR الفعلية؛ توافق ثلاثي مع كسر قمة/قاع مؤكد، دخول افتتاح الشمعة التالية، وقف و3 أهداف R. تجريبي وغير مضمون.',
      health: null,
      on: layers.gf,
      toggle: () => layers.gf = !layers.gf,
    ),
    (
      name: 'PO',
      emoji: '〰️',
      desc: 'POC متحرك؛ أسهم إعادة الاختبار الأصلية تبقى كما هي، وتظهر علامة توافق إضافية للشراء إذا كانت EPRO وHH وFR كلها فوق POC، وللبيع إذا كانت كلها تحته، بعد إغلاق الشمعة. الإشارات إرشادية وليست ضماناً',
      health: null,
      on: layers.po,
      toggle: () => layers.po = !layers.po,
    ),
    (
      name: 'خط السيولة',
      emoji: '💧',
      desc: 'خط سيولة واحد ينتقل إلى أحدث منطقة مؤكدة عند الإغلاق، ويصل بين المستويات بخط مائل؛ إشارات وصفقات LO كما هي',
      health: null,
      on: layers.lo,
      toggle: () => layers.lo = !layers.lo,
    ),
    (
      name: 'VO',
      emoji: '🧬',
      desc: 'يعتمد الاتجاه وتوافق الفريم الأعلى على EPRO: سحب سيولة + كسر هيكل + اندفاع؛ لا ضمان للنتيجة',
      health: null,
      on: layers.quantum,
      toggle: () => layers.quantum = !layers.quantum,
    ),
    (
      name: 'OR',
      emoji: '🧱',
      desc: 'SMC مستقل: سحب السيولة + كسر الهيكل + Order Block/FVG + إعادة الاختبار، مع الدخول والوقف وTP1 وTP2',
      health: null,
      on: layers.or,
      toggle: () => layers.or = !layers.or,
    ),
    (
      name: 'OR Flow',
      emoji: '〰️',
      desc: 'حزام بصري متعدد الطبقات حول السعر مع لوحة ضغط سفلية وإشارات BUY وSELL',
      health: null,
      on: layers.orFlow,
      toggle: () {
        layers.orFlow = !layers.orFlow;
        if (layers.orFlow) {
          layers.sub = 'or_flow';
        } else if (layers.sub == 'or_flow') {
          layers.sub = 'rsi';
        }
      },
    ),
    (
      name: 'GH',
      emoji: '📊',
      desc: 'GH v14: زخم مطبّع بالتذبذب مع فلترة أقوى للحركة والاختراق وتوافق الفريم الأعلى؛ يعرض الدخول والوقف وTP1/TP2/TP3. تجريبي وغير مضمون.',
      health: null,
      on: layers.edgeCore,
      toggle: () => layers.edgeCore = !layers.edgeCore,
    ),
    (
      name: 'CD',
      emoji: '🕯️',
      desc: 'اتجاه شمعة اليوم من افتتاحها، ثم دخول 1m/5m/15m بعد تثبيت الاتجاه والتصحيح وتأكيد الاستمرار؛ يعرض Entry وSL وTP1/TP2/TP3.',
      health: null,
      on: layers.cd,
      toggle: () => layers.cd = !layers.cd,
    ),
    (
      name: 'D',
      emoji: 'D',
      desc: 'EMA 21/55 + RSI/ADX + اختراق محور مؤكد؛ دخول ووقف وأهداف ATR • ليست ضماناً للأداء',
      health: null,
      on: layers.d,
      toggle: () => layers.d = !layers.d,
    ),
    (
      name: 'TR',
      emoji: '🔁',
      desc: 'BOS بإغلاق فوق/تحت Swing مؤكد + FVG على شمعة الكسر + إعادة اختبار منتصف المنطقة؛ الوقف خلف Protected High/Low والأهداف 1R/2R/3R',
      health: null,
      on: layers.tr,
      toggle: () => layers.tr = !layers.tr,
    ),
    (
      name: 'المايسترو',
      emoji: '🎼',
      desc: 'Flow Core v8: خطة تداول داخل الشارت مع ENTRY وSL وTP1 وTP2 وTP3؛ يمكن تشغيله أو إيقافه مستقلًا',
      health: null,
      on: layers.maestro,
      toggle: () => layers.maestro = !layers.maestro,
    ),
    (
      name: 'TP',
      emoji: '🎯',
      desc: 'BOS + إعادة اختبار جسم منطقة العرض/الطلب؛ الوقف خلف المنطقة والهدف 4R. يدعم 30m و1h و4h واليومي. نتائج الاختبار تعتمد على الفريم والسوق.',
      health: null,
      on: layers.tp,
      toggle: () => layers.tp = !layers.tp,
    ),
    (
      name: 'AN0',
      emoji: '🛡️',
      desc: 'EMA 21/55 + ADX/DI + سحب سيولة ثم BOS وFVG وإعادة اختبار مؤكدة بعد الإغلاق؛ دخول وإبطال وهدف إرشادي 1.5R. قد يخسر ولا يضمن عدم ضرب الوقف.',
      health: null,
      on: layers.an0,
      toggle: () => layers.an0 = !layers.an0,
    ),
    (
      name: 'Edge Algo',
      emoji: '📊',
      desc: 'مراحل السوق: تجميع/سحب سيولة/انطلاق، مع إشارات شراء وبيع ومستويات دخول ووقف و3 أهداف؛ نموذج تقريبي غير مختبر',
      health: null,
      on: layers.elgo,
      toggle: () => layers.elgo = !layers.elgo,
    ),
    (
      name: 'ZA',
      emoji: '🎯',
      desc: 'منطق ZA ثابت بلا مرشحات اختيارية؛ على H4 تستخدم النوافذ المكافئة زمنيًا لـD1، ووزن PVT معطل',
      health: null,
      on: layers.za,
      toggle: () => layers.za = !layers.za,
    ),
    (
      name: 'RSI سريع',
      emoji: '⚡',
      desc: 'Cutler RSI بفترة 7؛ انعطاف مؤكد بعد إغلاق الشمعة، ودرجة A–E تصف عمق التشبع السابق لا احتمال الربح',
      health: null,
      on: layers.rsiGrade7,
      toggle: () => layers.rsiGrade7 = !layers.rsiGrade7,
    ),
    (
      name: 'هيكل Z',
      emoji: '🟢',
      desc: 'دوائر انتقال الهيكل: أخضر للصعود وأحمر للهبوط؛ وصف للسياق وليس دخولاً',
      health: null,
      on: layers.structureDots,
      toggle: () => layers.structureDots = !layers.structureDots,
    ),
    (
      name: 'Z',
      emoji: '🧪',
      desc: 'يحلل الشارت كله ويعطي شراء أو بيع مع الدخول والوقف والأهداف، وأسهمه على الشموع',
      health: null,
      on: layers.zz,
      toggle: () => layers.zz = !layers.zz,
    ),
    (
      name: 'King',
      emoji: '🤖',
      desc: 'متكيف تلقائياً بـ EPRO: موقع السعر وميل EPRO + الفريم الأعلى + ADX، بلا أزرار أو إعدادات.',
      health: st.kingHealthNow,
      on: layers.king,
      toggle: () => layers.king = !layers.king,
    ),
    (
      name: 'الإجماع',
      emoji: '🤝',
      desc: 'إشارة كلما اتفق مؤشران أو أكثر، والنجوم = اتفاق أكبر',
      health: st.voteHealth,
      on: layers.vote,
      toggle: () => layers.vote = !layers.vote,
    ),
    (
      name: 'AK',
      emoji: '🎯',
      desc: 'الأدق: أقوى التوصيات فقط',
      health: st.akHealth,
      on: layers.aiak,
      toggle: () => layers.aiak = !layers.aiak,
    ),
    (
      name: 'MTF',
      emoji: '🧭',
      desc: 'إشارات King من فريمات أكبر وأصغر معاً',
      health: st.mtfHealth,
      on: layers.mtf,
      toggle: () {
        layers.mtf = !layers.mtf;
        st.setMtf(layers.mtf);
      },
    ),
    (
      name: 'Fast',
      emoji: '⚡',
      desc: 'أكثر الإشارات: King من 3 فريمات معاً',
      health: st.fastHealth,
      on: layers.fast,
      toggle: () {
        layers.fast = !layers.fast;
        st.setFast(layers.fast);
      },
    ),
    (
      name: 'FZ',
      emoji: '📐',
      desc: 'مناطق فيبوناتشي: إشارة عند الارتداد أو الكسر',
      health: st.fzHealth,
      on: layers.fz,
      toggle: () => layers.fz = !layers.fz,
    ),
    (
      name: 'TZ',
      emoji: '🧱',
      desc: 'قناة الترند المستقبلية: خضراء لمن الترند صاعد وبرتقالية لمن نازل، تمتد لقدام مع السعر المتوقع، و◆ عند بداية كل ترند',
      health: null,
      on: layers.tz,
      toggle: () => layers.tz = !layers.tz,
    ),
    (
      name: 'Q',
      emoji: '🗺️',
      desc: 'أين سيكون السعر غالباً قريباً، وهل السوق هادئ أو متحرك',
      health: null,
      on: layers.q,
      toggle: () => layers.q = !layers.q,
    ),
    (
      name: 'PQ',
      emoji: '🔷',
      desc: 'النجوم + SM + Alka في مؤشر واحد',
      health: null,
      on: layers.pq,
      toggle: () => layers.pq = !layers.pq,
    ),
    (
      name: 'LT',
      emoji: '🏔️',
      desc: 'استثمار بعيد المدى (يومي، شراء فقط) — صفقتان تقريباً في الشهر',
      health: null,
      on: layers.lt,
      toggle: () => layers.lt = !layers.lt,
    ),
    (
      name: 'نجوم',
      emoji: '⭐',
      desc: 'إشارات Mp مع نجوم الثقة',
      health: null,
      on: layers.star,
      toggle: () => layers.star = !layers.star,
    ),
    if (st.symbol.category == 'metal')
      (
        name: 'DM',
        emoji: '🥇',
        desc: 'خاص بالذهب: مع الترند اليومي في السوق الهادئ',
        health: st.dmHealth,
        on: layers.dm,
        toggle: () => layers.dm = !layers.dm,
      ),
    (
      name: 'KM',
      emoji: '💎',
      desc: 'SM في السوق الهادئ — قليلة ودقيقة',
      health: st.kmHealthNow,
      on: layers.km,
      toggle: () => layers.km = !layers.km,
    ),
    (
      name: 'ST',
      emoji: '🧠',
      desc: 'نموذج متعلّم يختار أفضل إشارات Mp',
      health: st.stHealthNow,
      on: layers.st,
      toggle: () => layers.st = !layers.st,
    ),
    (
      name: 'SM',
      emoji: '〰️',
      desc: 'إشارات Mp مع شريط المتوسطات',
      health: st.smHealthNow,
      on: layers.sm,
      toggle: () => layers.sm = !layers.sm,
    ),
    (
      name: 'Mp',
      emoji: '👑',
      desc: 'دمج مؤشراتنا الأساسية، بفلتر King',
      health: st.mpHealth,
      on: layers.mp,
      toggle: () => layers.mp = !layers.mp,
    ),
    (
      name: 'Prime',
      emoji: '✨',
      desc: 'Mp2 متكيف حسب الفريم مع تأكيدات السوق',
      health: st.mpHealth,
      on: layers.prime,
      toggle: () => layers.prime = !layers.prime,
    ),
    (
      name: 'Mp2',
      emoji: '🛡️',
      desc: 'نسخة Mp بفلتر تكيفي أقوى لإشارات 0.1',
      health: st.mpHealth,
      on: layers.mp2,
      toggle: () => layers.mp2 = !layers.mp2,
    ),
    (
      name: 'ALL',
      emoji: '🔗',
      desc: 'دمج AAB و Alka، بفلتر King',
      health: st.allHealthNow,
      on: layers.all,
      toggle: () => layers.all = !layers.all,
    ),
    (
      name: '0.1',
      emoji: '🎯',
      desc: 'مصيدة سيولة + شمعة رفض — الأضعف',
      health: st.zeroHealth,
      on: layers.zero,
      toggle: () => layers.zero = !layers.zero,
    ),
    (
      name: 'Alka',
      emoji: '🕯️',
      desc: 'شموع الانعكاس عند الدعم والمقاومة، بفلتر King',
      health: st.alkaHealthNow,
      on: layers.alka,
      toggle: () => layers.alka = !layers.alka,
    ),
    (
      name: 'AAB',
      emoji: '📈',
      desc: 'توصيات مع الدخول والوقف والأهداف',
      health: st.aabHealthNow,
      on: layers.sigs,
      toggle: () => layers.sigs = !layers.sigs,
    ),
  ];

  /// زر "المؤشرات": أسماء المشغّل منها (كل اسم بلون حالته على هذا السوق) — يفتح لوحة كل المؤشرات.
  Widget _indButton(
    List<
      ({
        String name,
        String emoji,
        String desc,
        IndHealth? health,
        bool on,
        VoidCallback toggle,
      })
    >
    on,
  ) {
    Color col(IndHealth? h) => switch (h?.light) {
      'green' => AppColors.up,
      'yellow' => AppColors.gold,
      'red' => AppColors.down,
      _ => AppColors.muted,
    };
    // كل اسم بلون حالته على هذا السوق (أخضر قوي، ذهبي متوسط، أحمر ضعيف)
    final spans = <InlineSpan>[
      for (final (q, x) in on.indexed) ...[
        if (q > 0)
          const TextSpan(
            text: ' · ',
            style: TextStyle(color: AppColors.muted),
          ),
        TextSpan(
          text: x.name,
          style: TextStyle(
            color: x.health == null ? AppColors.text : col(x.health),
          ),
        ),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          boxShadow: [
            BoxShadow(
              color: AppColors.tvBlue.withValues(alpha: 0.30),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: AppColors.tvBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _showIndicators,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  const Text(
                    'ƒx',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: on.isEmpty
                        ? const Text(
                            'المؤشرات',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                        : Text.rich(
                            TextSpan(children: spans),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  if (on.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${on.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.keyboard_arrow_up_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// لوحة المؤشرات: بحث + فلاتر + أقسام قابلة للطي + تخزين مؤقت للحالة الحية.
  void _showIndicators() {
    final searchCtl = TextEditingController();
    var query = '';
    var filter = 'all'; // all | active | high_acc | frequent | zones
    final collapsed = <String>{};
    final liveCache = <String, String>{};
    String? cacheKey;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.tvBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: AppColors.tvBorder, width: 0.8),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final st = context.watch<AppState>();
          final inds = _indicators(st);
          final nextKey =
              '${st.symbol.code}|${st.tf}|${st.candles.length}|${st.starMin}|'
              '${st.mtfOn}|${st.fastOn}|${layers.epro}|${layers.po}|${layers.zz}|${layers.za}';
          if (cacheKey != nextKey) {
            cacheKey = nextKey;
            liveCache.clear();
          }

          // دقة كل مؤشر على بيانات لم يرها (بهدف 1R) — لشريط الدقة والترتيب
          const acc = <String, double>{
            'AK': 66,
            'King': 59.3,
            'MTF': 57.5,
            'Fast': 56.5,
            'الإجماع': 56.2,
            'FZ': 54.0,
            'AAB': 62.4,
            'SM': 60.5,
            'نجوم': 61.3,
            'PQ': 61.3,
            'ST': 60.6,
            'KM': 63.3,
            'DM': 59.2,
            'LT': 67,
            'Mp': 57.0,
            'ALL': 60.3,
            'Alka': 59.6,
            '0.1': 52.4,
          };
          final byName = {for (final x in inds) x.name: x};
          const groups = <(String, String, IconData, List<String>)>[
            (
              'ابدأ هنا',
              'مؤشرات مستقلة قابلة للتشغيل',
              Icons.emoji_events_rounded,
              [
                'WA',
                'OR',
                'OR Flow',
                'EPRO',
                'PO',
                'HH',
                'FR',
                'WE',
                'SS',
                'NX',
                'W',
                'T',
                'HX',
                'IS',
                'GF',
                'AOR',
                'AM',
                'NOVA',
                'GH',
                'CD',
                'VO',
                'خط السيولة',
                'D',
                'TR',
                'المايسترو',
                'TP',
                'AN0',
                'Edge Algo',
                'ZA',
                'RSI سريع',
                'هيكل Z',
                'Z',
                'King',
                'الإجماع',
                'Fast',
                'MTF',
              ],
            ),
            (
              'دقة عالية',
              'إشارات أقل لكن أدق',
              Icons.verified_rounded,
              ['AK', 'KM', 'AAB', 'SM', 'نجوم', 'PQ', 'ST', 'DM', 'Prime'],
            ),
            (
              'المناطق والخرائط',
              'أين يتجه السعر',
              Icons.map_rounded,
              ['TZ', 'FZ', 'Q'],
            ),
            (
              'بعيد المدى',
              'للاستثمار على الفريم اليومي',
              Icons.landscape_rounded,
              ['LT'],
            ),
            (
              'الأساسية',
              'المؤشرات التي بُني منها الذكاء',
              Icons.layers_rounded,
              ['Mp', 'Mp2', 'ALL', 'Alka', '0.1'],
            ),
          ];
          const highAccNames = <String>{
            'AK',
            'KM',
            'AAB',
            'SM',
            'نجوم',
            'PQ',
            'ST',
            'DM',
            'Prime',
            'LT',
            'ALL',
          };
          const zoneNames = <String>{'TZ', 'FZ', 'Q', 'خط السيولة', 'PO'};
          // كم إشارة يعطي كل مؤشر
          const freq = <String, int>{
            'Fast': 3,
            'الإجماع': 3,
            'Mp': 3,
            'King': 2,
            'MTF': 2,
            'SM': 2,
            'نجوم': 2,
            'PQ': 2,
            'ST': 2,
            'ALL': 2,
            'Alka': 2,
            'Z': 2,
            'ZA': 1,
            'AN0': 1,
            'TP': 1,
            'AK': 1,
            'KM': 1,
            'AAB': 1,
            'DM': 1,
            'FZ': 1,
            '0.1': 1,
            'LT': 0,
          };

          final activeNames = {for (final x in inds) if (x.on) x.name};
          final onCount = activeNames.length;

          // أوضاع جاهزة: تشغّل هذه المؤشرات فقط
          void preset(Set<String> names) {
            setState(() {
              for (final x in inds) {
                if (names.contains(x.name) != x.on) x.toggle();
              }
            });
            liveCache.clear();
            setSheet(() {});
          }

          bool isPresetActive(Set<String> names) =>
              activeNames.length == names.length &&
              activeNames.containsAll(names);

          String computeLive(
            ({
              String name,
              String emoji,
              String desc,
              IndHealth? health,
              bool on,
              VoidCallback toggle,
            })
            x,
          ) {
            final h = x.health;
            if (x.name == 'AOR') {
              final signals = aorSignals(st.candles);
              if (st.candles.length < 220) {
                return 'بانتظار 220 شمعة لتأكيد الترند وهيكل السوق';
              }
              if (signals.isEmpty) {
                return 'لا توجد إشارة شراء أو بيع مؤكدة الآن';
              }
              final latest = signals.last;
              final age = st.candles.length - 1 - latest.index;
              return age <= 2
                  ? 'إشارة ${latest.isBuy ? 'شراء' : 'بيع'} حديثة'
                  : 'آخر إشارة ${latest.isBuy ? 'شراء' : 'بيع'} منذ $age شمعة';
            }
            if (x.name == 'AM') {
              final signals = amSignals(st.candles);
              if (signals.isEmpty) return 'لا توجد إشارة AM مؤكدة الآن';
              final latest = signals.last;
              final age = st.candles.length - 1 - latest.index;
              return age <= 2
                  ? 'إشارة ${latest.isBuy ? 'شراء' : 'بيع'} حديثة'
                  : 'آخر إشارة ${latest.isBuy ? 'شراء' : 'بيع'} منذ $age شمعة';
            }
            if (x.name == 'EPRO') {
              if (st.candles.length < eproInitPeriod + 1) {
                return 'بانتظار 30 شمعة مكتملة لتهيئة المتوسط';
              }
              return x.on
                  ? 'خط متوسط EPRO المتكيف معروض'
                  : 'متوسط EPRO جاهز للعرض';
            }
            if (x.name == 'PO') {
              final volumeBars = st.candles
                  .where((c) => c.volume.isFinite && c.volume > 0)
                  .length;
              if (volumeBars == 0) {
                return 'مصدر البيانات لا يوفر حجماً صالحاً لحساب POC';
              }
              if (volumeBars < 150) {
                return 'بانتظار 150 شمعة بحجم صالح؛ المتوفر $volumeBars';
              }
              return x.on
                  ? 'الخط أخضر فوق POC وأحمر تحته؛ الأسهم الأصلية كما هي، وعلامة 3/3 عند اتفاق EPRO وHH وFR فوقه أو تحته بعد إغلاق الشمعة. الإشارات إرشادية وليست ضماناً'
                  : 'جاهز للتفعيل؛ الأسهم وإشارة 3/3 إرشادية وليست ضماناً للاتجاه';
            }
            if (x.name == 'خط السيولة') {
              final result = st.loResult;
              if (result == null) return 'جاري حساب مناطق السيولة…';
              final active = result.trades.where((t) => t.exitI < 0).toList();
              if (active.isNotEmpty) {
                final trade = active.last;
                return 'صفقة ${trade.dir > 0 ? 'شراء' : 'بيع'} مفتوحة • الهدف عند ${st.symbol.fmt(trade.tp3)}';
              }
              final pools = result.pools
                  .where((p) => !p.swept && p.touches >= 2)
                  .length;
              return pools == 0
                  ? 'بانتظار تجمع قمتين أو قاعين مؤكّدين'
                  : '$pools منطقة سيولة غير مسحوبة';
            }
            if (x.name == 'D') {
              final result = st.dResult;
              if (result == null) return 'جاري حساب D…';
              final active = result.trades.where((t) => t.exitI < 0).toList();
              if (active.isNotEmpty) {
                final trade = active.last;
                return 'صفقة ${trade.dir > 0 ? 'شراء' : 'بيع'} مفتوحة • ${trade.targetStage == 0 ? 'قبل T1' : 'بعد T1'}';
              }
              return result.trades.isEmpty
                  ? 'لا توجد إشارة D مؤكدة ضمن البيانات'
                  : '${result.trades.length} صفقة تاريخية • الأداء غير مثبت';
            }
            if (x.name == 'TR') {
              final result = st.trResult;
              if (result == null) return 'جاري حساب TR…';
              final active = result.trades.where((t) => t.exitI < 0).toList();
              if (active.isNotEmpty) {
                final trade = active.last;
                return 'صفقة ${trade.dir > 0 ? 'شراء' : 'بيع'} مفتوحة • دخول ${st.symbol.fmt(trade.entry)}';
              }
              return result.trades.isEmpty
                  ? 'انتظار BOS + FVG + إعادة اختبار'
                  : '${result.trades.length} صفقة TR تاريخية • الأداء غير مثبت';
            }
            if (x.name == 'TP') {
              final candleDuration = tpDurationForTimeframe(st.tf);
              if (candleDuration == null) {
                return 'يدعم 30m و1h و4h واليومي فقط';
              }
              if (st.candles.length < 20) {
                return 'بانتظار شموع كافية على ${st.tf}';
              }
              final result = buildTp(
                st.candles,
                candleDuration: candleDuration,
              );
              final latest = result.latest;
              if (latest == null) return 'بانتظار BOS وإعادة اختبار المنطقة';
              final age = st.candles.length - 1 - latest.signalI;
              final side = latest.isBuy ? 'شراء' : 'بيع';
              return latest.isOpen
                  ? 'صفقة $side • هدف 4R عند ${st.symbol.fmt(latest.target4R)}'
                  : 'آخر إشارة $side منذ $age شمعة • هدف 4R';
            }
            if (x.name == 'AN0') {
              final result = st.an0Result;
              if (result == null) return 'جاري حساب AN0…';
              final latest = result.latest;
              if (latest == null) {
                return 'لا توجد إشارة؛ ينتظر اجتماع الاتجاه والسحب والكسر وإعادة الاختبار';
              }
              final age = st.candles.length - 1 - latest.index;
              final when = age <= 2
                  ? 'إشارة ${latest.direction > 0 ? 'شراء' : 'بيع'} حديثة'
                  : 'آخر ${latest.direction > 0 ? 'شراء' : 'بيع'} منذ $age شمعة';
              return '$when • دخول ${st.symbol.fmt(latest.entry)} • إبطال ${st.symbol.fmt(latest.invalidation)}';
            }
            if (x.name == 'VO') {
              final result = st.quantumResult;
              if (result == null) return 'جاري حساب VO…';
              final active = result.trades.where((t) => t.exitI < 0).toList();
              if (active.isNotEmpty) {
                final trade = active.last;
                return 'صفقة ${trade.dir > 0 ? 'شراء' : 'بيع'} • توافق ${trade.score}/6 • ${trade.setup}';
              }
              return result.trades.isEmpty
                  ? 'لا توجد إشارة انتقائية الآن — وهذا مقصود'
                  : '${result.trades.length} إشارة قليلة تاريخية • راجع الاختبار';
            }
            if (x.name == 'OR') {
              final result = st.smcResult;
              if (result == null) return 'جاري حساب OR…';
              if (result.signals.isEmpty) {
                return 'لا توجد إشارة OR مكتملة الآن — بانتظار SMC صالح';
              }
              final signal = result.signals.last;
              return '${signal.dir > 0 ? 'BUY' : 'SELL'} • دخول ${st.symbol.fmt(signal.entry)} • وقف ${st.symbol.fmt(signal.stop)}';
            }
            if (x.name == 'Edge Algo') {
              final result = st.elgo;
              if (result == null) return 'جاري الحساب…';
              return result.signals.isEmpty
                  ? 'لا توجد إشارات ضمن البيانات الحالية • الأداء غير مثبت'
                  : '${result.signals.length} إشارة ضمن البيانات • الأداء غير مثبت';
            }
            if (x.name == 'ZA') {
              return zaResultFor(st)?.status ??
                  (x.on ? 'جاري حساب ZA…' : 'جاهز للتفعيل');
            }
            if (x.name == 'RSI سريع') {
              return rsiGradeStatus(st.candles);
            }
            if (x.name == 'WA' ||
                x.name == 'OR Flow' ||
                x.name == 'HH' ||
                x.name == 'FR' ||
                x.name == 'WE' ||
                x.name == 'SS' ||
                x.name == 'NX' ||
                x.name == 'W' ||
                x.name == 'T' ||
                x.name == 'HX' ||
                x.name == 'IS' ||
                x.name == 'GF' ||
                x.name == 'GH' ||
                x.name == 'CD' ||
                x.name == 'المايسترو' ||
                x.name == 'هيكل Z') {
              if (st.candles.length < 60) {
                return 'بانتظار شموع كافية على ${st.tf}';
              }
              return x.on ? 'مفعّل على الشارت' : 'جاهز للتفعيل';
            }
            if (x.name == 'Z') {
              final zr = zResultFor(st);
              if (zr == null) return x.on ? 'جاري الحساب…' : 'جاهز للتفعيل';
              if (zr.lean == 0) return x.on ? 'لا إشارة واضحة الآن' : 'جاهز للتفعيل';
              if (zr.signal == 0 && zr.quality == 0) {
                return 'لا إشارة الآن (الشروط غير متحققة)';
              }
              return zr.reliable
                  ? 'مثبت على بيانات لم تُستخدم في الاختيار'
                  : 'لم يثبت تفوقه بعد على هذا الفريم';
            }
            if (x.name == 'نجوم') {
              return st.starMin == 0
                  ? 'يظهر: كل الإشارات'
                  : 'يظهر: ${st.starMin} نجوم فما فوق';
            }
            if (x.name == 'LT') return _ltStatus(st);
            if (x.name == 'TZ') {
              final td = trendZoneCached(st.candles);
              if (td.zone.isEmpty) return 'جاهز للتفعيل';
              final fc = futureChannels(st.candles);
              final now = fc.isEmpty ? td.zone.last : fc.last.dir;
              return now > 0
                  ? 'الآن: السوق صاعد 🟢'
                  : now < 0
                  ? 'الآن: السوق هابط 🔴'
                  : 'الآن: السوق متذبذب';
            }
            if (x.name == 'Q') {
              final q = st.qR;
              if (q == null) return x.on ? 'جاري الحساب…' : 'جاهز للتفعيل';
              return 'السوق ${q.regimeAr} • ${q.leanUp
                  ? 'أقرب للصعود'
                  : q.leanDown
                  ? 'أقرب للهبوط'
                  : 'الاتجاه غير واضح'}';
            }
            if (x.name == 'PQ') {
              return st.pqV == null || st.pqV!.closed == 0
                  ? (x.on ? 'جاري الحساب…' : 'جاهز للتفعيل')
                  : 'الآن ${(st.pqV!.winRate * 100).toStringAsFixed(0)}% من ${st.pqV!.closed}';
            }
            if (x.name == 'MTF' && !st.mtfOn) return 'شغّله ليظهر أداؤه الآن';
            if (x.name == 'Fast' && !st.fastOn) return 'شغّله ليظهر أداؤه الآن';
            if (h == null) {
              return x.on ? 'مفعّل على الشارت' : 'جاهز للتفعيل';
            }
            if (h.trades < 20) return 'عينة صغيرة (${h.trades} صفقة)';
            return 'الآن ${(h.winRate * 100).toStringAsFixed(0)}% من ${h.trades} صفقة';
          }

          String live(
            ({
              String name,
              String emoji,
              String desc,
              IndHealth? health,
              bool on,
              VoidCallback toggle,
            })
            x,
          ) => liveCache.putIfAbsent(x.name, () => computeLive(x));

          bool matches(
            ({
              String name,
              String emoji,
              String desc,
              IndHealth? health,
              bool on,
              VoidCallback toggle,
            })
            x,
          ) {
            final q = query.trim().toLowerCase();
            if (q.isNotEmpty) {
              final inName = x.name.toLowerCase().contains(q);
              final inDesc = x.desc.toLowerCase().contains(q);
              if (!inName && !inDesc) return false;
            }
            return switch (filter) {
              'active' => x.on,
              'high_acc' => (acc[x.name] ?? 0) >= 60 || highAccNames.contains(x.name),
              'frequent' => (freq[x.name] ?? 0) >= 2,
              'zones' => zoneNames.contains(x.name),
              _ => true,
            };
          }

          Widget card(
            ({
              String name,
              String emoji,
              String desc,
              IndHealth? health,
              bool on,
              VoidCallback toggle,
            })
            x,
          ) {
            final h = x.health;
            final col = x.name == 'LT'
                ? ((st.ltR?.signals.any((s) => s.exitI < 0) ?? false)
                      ? AppColors.up
                      : AppColors.muted)
                : switch (h?.light) {
                    'green' => AppColors.up,
                    'yellow' => AppColors.gold,
                    'red' => AppColors.down,
                    _ => AppColors.muted,
                  };
            final hasAcc = acc.containsKey(x.name);
            final a = acc[x.name] ?? 50;
            final barCol = a >= 60
                ? AppColors.up
                : a >= 55
                ? AppColors.gold
                : AppColors.muted;
            final f = freq[x.name];
            final (fTxt, fCol) = x.name == 'Edge Algo'
                ? ('مراحل السوق', AppColors.accent)
                : x.name == 'PO'
                ? ('خط + إشارات', AppColors.accent)
                : x.name == 'EPRO'
                ? ('متوسط متكيف', AppColors.accent)
                : x.name == 'AOR' || x.name == 'AM' || x.name == 'TP'
                ? ('شراء وبيع', AppColors.accent)
                : switch (f) {
                    3 => ('إشارات كثيرة', AppColors.up),
                    2 => ('متوسطة', AppColors.gold),
                    1 => ('قليلة', AppColors.accent),
                    0 => ('نادرة', AppColors.muted),
                    _ => ('خريطة', AppColors.muted),
                  };
            return AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                gradient: x.on
                    ? LinearGradient(
                        colors: [
                          AppColors.tvBlue.withValues(alpha: 0.16),
                          AppColors.tvPanel,
                        ],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      )
                    : null,
                color: x.on ? null : AppColors.tvPanel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: x.on
                      ? AppColors.tvBlue.withValues(alpha: 0.72)
                      : AppColors.tvBorderSoft,
                  width: x.on ? 1.2 : 0.8,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(x.toggle);
                    liveCache.remove(x.name);
                    setSheet(() {});
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8.5,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: x.on ? AppColors.tvBlueLight : col,
                            shape: BoxShape.circle,
                            boxShadow: x.on
                                ? [
                                    BoxShadow(
                                      color: AppColors.tvBlue.withValues(
                                        alpha: 0.6,
                                      ),
                                      blurRadius: 6,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      x.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: x.on
                                            ? const Color(0xFF93C5FD)
                                            : AppColors.text,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  if (hasAcc) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: barCol.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '${a.toStringAsFixed(a == a.roundToDouble() ? 0 : 1)}%',
                                        style: TextStyle(
                                          color: barCol,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.tvSurface,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      fTxt,
                                      style: TextStyle(
                                        color: fCol,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                x.desc,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.tvMuted,
                                  fontSize: 10.5,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                live(x),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: col == AppColors.muted
                                      ? AppColors.tvDim
                                      : col,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 34,
                          height: 19,
                          padding: const EdgeInsets.all(2),
                          alignment: x.on
                              ? AlignmentDirectional.centerStart
                              : AlignmentDirectional.centerEnd,
                          decoration: BoxDecoration(
                            color: x.on
                                ? AppColors.tvBlue
                                : const Color(0xFF273043),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: x.on
                                  ? AppColors.tvBlue
                                  : const Color(0xFF35415A),
                            ),
                            boxShadow: x.on
                                ? [
                                    BoxShadow(
                                      color: AppColors.tvBlue.withValues(
                                        alpha: 0.45,
                                      ),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: x.on
                                  ? Colors.white
                                  : const Color(0xFF94A3B8),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          Widget grid(List<String> names) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final n in names)
                if (byName[n] != null) card(byName[n]!),
            ],
          );

          Widget optBox(List<Widget> kids) => Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.gold.withOpacity(0.4),
                width: 0.8,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: kids,
            ),
          );

          // King متكيف تلقائياً بـ EPRO بلا أزرار: يُشدّد الحد في السوق الهادئ ويخفي إشارات تضارب الاتجاه.
          final kingOpts = optBox([
            const Text(
              'King متكيف تلقائياً بـ EPRO (بلا أزرار)',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            for (final (st0, desc0) in const [
              ('⭐⭐⭐', 'توافق EPRO + الفريم الأعلى + ADX>20 + ثقة ≥30% (~71.3%)'),
              ('⭐⭐', 'توافق 3/3 + ثقة ≥50%'),
              ('⭐', 'توافق 3/3 + ADX>20 + ثقة ≥70%'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(st0, style: const TextStyle(fontSize: 11.5)),
                    ),
                    Expanded(
                      child: Text(
                        desc0,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const Text(
              'يخفي تلقائياً الإشارات التي تخالف موقع أو ميل EPRO أو الفريم الأعلى، ويشدّد الحد في السوق الهادئ (ADX≤20). اختبار 4 أسواق 2021-2026: الدقة 64.1% ومعامل الربح 1.90 (+95R مقابل +76.5R سابقاً).',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 10.5,
                height: 1.4,
              ),
            ),
          ]);
          final starOpts = optBox([
            Row(
              children: [
                const Text(
                  'أقل عدد نجوم:',
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                _seg(
                  const [('0', 'الكل'), ('1', '1'), ('2', '2'), ('3', '3')],
                  '${st.starMin}',
                  (v) {
                    st.setStarMin(int.parse(v));
                    liveCache.remove('نجوم');
                    setSheet(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
          ]);
          final zaOpts = optBox([
            const Text(
              'منطق ZA الثابت — بلا مرشحات اختيارية',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'المنطق ثابت بلا مرشحات اختيارية، ووزن PVT معطّل. على H4 يطابق الإعداد المختبر زمنياً: EMA120/300، وSMA48/126، وFourier144، وميل EMA300 لثلاثين شمعة، وATR84، وsweep90، وبنية1080، وفاصل إشارات18. نطاق VWMA120 ± 0.75 ATR للعرض فقط؛ مستويات الصفقة توضيحية وليست أوامر تداول.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 10.5,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'تُحسب المكونات من الشمعة المغلقة وما قبلها فقط؛ ولا تضمن الإشارات نتيجة مستقبلية.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 10.5,
                height: 1.4,
              ),
            ),
          ]);

          final isFiltering = query.trim().isNotEmpty || filter != 'all';
          final filteredNames = [
            for (final x in inds)
              if (matches(x)) x.name,
          ];

          final chips = <(String, String)>[
            ('all', 'الكل (${inds.length})'),
            ('active', 'المشغّل ($onCount)'),
            ('high_acc', 'دقة عالية'),
            ('frequent', 'إشارات كثيرة'),
            ('zones', 'مناطق وخرائط'),
          ];

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.88,
            minChildSize: 0.5,
            maxChildSize: 0.96,
            builder: (_, ctl) => Column(
              children: [
                // رأس ثابت: مقبض + عنوان + بحث + فلاتر
                Container(
                  color: AppColors.tvSurface,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFF334155),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.tvBlue.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'ƒx',
                              style: TextStyle(
                                color: AppColors.tvBlueLight,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'المؤشرات',
                                  style: TextStyle(
                                    color: AppColors.text,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    height: 1.15,
                                  ),
                                ),
                                Text(
                                  '${st.symbol.code} • ${st.tf.toUpperCase()}',
                                  style: const TextStyle(
                                    color: AppColors.tvMuted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: onCount > 0
                                  ? AppColors.tvBlue.withValues(alpha: 0.16)
                                  : AppColors.tvPanel,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: onCount > 0
                                    ? AppColors.tvBlue.withValues(alpha: 0.55)
                                    : AppColors.tvBorder,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              'مشغّل: $onCount',
                              style: TextStyle(
                                color: onCount > 0
                                    ? AppColors.tvBlueLight
                                    : AppColors.tvMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (onCount > 0) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                setState(() {
                                  for (final x in inds) {
                                    if (x.on) x.toggle();
                                  }
                                });
                                liveCache.clear();
                                setSheet(() {});
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.tvDown.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.tvDown.withValues(
                                      alpha: 0.35,
                                    ),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Text(
                                  'إيقاف الكل',
                                  style: TextStyle(
                                    color: AppColors.tvDown,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      // حقل البحث
                      SizedBox(
                        height: 36,
                        child: TextField(
                          controller: searchCtl,
                          onChanged: (v) => setSheet(() => query = v),
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 12.5,
                          ),
                          decoration: InputDecoration(
                            hintText: 'ابحث باسم المؤشر أو وظيفته…',
                            hintStyle: const TextStyle(
                              color: AppColors.tvDim,
                              fontSize: 12,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: AppColors.tvDim,
                            ),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: AppColors.tvMuted,
                                    ),
                                    onPressed: () {
                                      searchCtl.clear();
                                      setSheet(() => query = '');
                                    },
                                  ),
                            filled: true,
                            fillColor: AppColors.tvPanel,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 0,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: const BorderSide(
                                color: AppColors.tvBorder,
                                width: 0.8,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: const BorderSide(
                                color: AppColors.tvBorder,
                                width: 0.8,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: const BorderSide(
                                color: AppColors.tvBlue,
                                width: 1.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // شرائح الفلترة السريعة
                      SizedBox(
                        height: 29,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: chips.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (_, i) {
                            final (id, label) = chips[i];
                            final selected = filter == id;
                            return InkWell(
                              borderRadius: BorderRadius.circular(7),
                              onTap: () => setSheet(() => filter = id),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 4,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.tvBlue
                                      : AppColors.tvPanel,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.tvBlue
                                        : AppColors.tvBorder,
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : AppColors.tvMuted,
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // قائمة المؤشرات القابلة للتمرير
                Expanded(
                  child: ListView(
                    controller: ctl,
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                    children: [
                      if (!isFiltering) ...[
                        // أوضاع جاهزة بلمسة
                        Row(
                          children: [
                            for (final (name, sub, icon, names)
                                in <(String, String, IconData, Set<String>)>[
                                  (
                                    'الأدق',
                                    'AK + KM',
                                    Icons.gps_fixed_rounded,
                                    {'AK', 'KM'},
                                  ),
                                  (
                                    'متوازن',
                                    'King + MTF',
                                    Icons.balance_rounded,
                                    {'King', 'MTF'},
                                  ),
                                  (
                                    'إشارات كثيرة',
                                    'الإجماع + Fast',
                                    Icons.bolt_rounded,
                                    {'الإجماع', 'Fast'},
                                  ),
                                ])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  child: Material(
                                    color: isPresetActive(names)
                                        ? AppColors.gold.withOpacity(0.16)
                                        : AppColors.card,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                      side: BorderSide(
                                        color: isPresetActive(names)
                                            ? AppColors.gold
                                            : AppColors.gold.withOpacity(0.35),
                                        width: isPresetActive(names)
                                            ? 1.4
                                            : 0.8,
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(11),
                                      onTap: () => preset(names),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                          horizontal: 4,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              icon,
                                              size: 18,
                                              color: AppColors.gold,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              name,
                                              style: TextStyle(
                                                color: isPresetActive(names)
                                                    ? AppColors.gold
                                                    : AppColors.text,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            Text(
                                              sub,
                                              style: const TextStyle(
                                                color: AppColors.muted,
                                                fontSize: 9.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'النسبة = دقة المؤشر في اختبار على بيانات لم يرها. السطر الملوّن = أداؤه الآن على هذا السوق.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 10.5,
                            height: 1.35,
                          ),
                        ),
                        for (final (title, hint, icon, names) in groups) ...[
                          Builder(
                            builder: (_) {
                              final valid = [
                                for (final n in names)
                                  if (byName[n] != null) n,
                              ];
                              final secOn = valid
                                  .where((n) => activeNames.contains(n))
                                  .length;
                              final isClosed = collapsed.contains(title);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 12),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => setSheet(() {
                                      if (isClosed) {
                                        collapsed.remove(title);
                                      } else {
                                        collapsed.add(title);
                                      }
                                    }),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 5,
                                        horizontal: 2,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            icon,
                                            size: 16,
                                            color: AppColors.gold,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            title,
                                            style: const TextStyle(
                                              color: AppColors.text,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.card,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: AppColors.border,
                                                width: 0.7,
                                              ),
                                            ),
                                            child: Text(
                                              '${valid.length}',
                                              style: const TextStyle(
                                                color: AppColors.muted,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (secOn > 0) ...[
                                            const SizedBox(width: 5),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: AppColors.gold
                                                    .withOpacity(0.16),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '$secOn نشط',
                                                style: const TextStyle(
                                                  color: AppColors.gold,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              hint,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.muted,
                                                fontSize: 10.5,
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            isClosed
                                                ? Icons
                                                      .keyboard_arrow_down_rounded
                                                : Icons
                                                      .keyboard_arrow_up_rounded,
                                            size: 18,
                                            color: AppColors.muted,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (!isClosed) ...[
                                    const SizedBox(height: 6),
                                    grid(valid),
                                    if (valid.contains('King') && layers.king)
                                      kingOpts,
                                    if (valid.contains('نجوم') && layers.star)
                                      starOpts,
                                    if (valid.contains('ZA')) zaOpts,
                                  ],
                                ],
                              );
                            },
                          ),
                        ],
                      ] else if (filteredNames.isEmpty) ...[
                        const SizedBox(height: 40),
                        const Icon(
                          Icons.search_off_rounded,
                          size: 40,
                          color: AppColors.muted,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'لا توجد مؤشرات مطابقة',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'جرّب كلمة بحث أخرى أو امسح الفلتر',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              searchCtl.clear();
                              setSheet(() {
                                query = '';
                                filter = 'all';
                              });
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('عرض كل المؤشرات'),
                          ),
                        ),
                      ] else ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'النتائج: ${filteredNames.length}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        grid(filteredNames),
                        if (filteredNames.contains('King') && layers.king)
                          kingOpts,
                        if (filteredNames.contains('نجوم') && layers.star)
                          starOpts,
                        if (filteredNames.contains('ZA')) zaOpts,
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 12),
                  decoration: const BoxDecoration(
                    color: AppColors.tvSurface,
                    border: Border(
                      top: BorderSide(color: AppColors.tvBorderSoft, width: 1),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Text.rich(
                          TextSpan(
                            style: const TextStyle(
                              color: AppColors.tvMuted,
                              fontSize: 12,
                            ),
                            children: [
                              const TextSpan(text: 'مفعّل الآن: '),
                              TextSpan(
                                text: '$onCount',
                                style: const TextStyle(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const TextSpan(text: ' مؤشرات'),
                            ],
                          ),
                        ),
                        const Spacer(),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.tvBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text(
                            'تطبيق',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(searchCtl.dispose);
  }

  /// سطر يشرح لماذا أُخفي مؤشر ضعيف، مع زر "إظهار".
  Widget _hiddenNotice(String name, IndHealth h, String key) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '🔴 $name ضعيف الآن على هذا السوق: ${h.summary} — إشاراته مخفية',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ),
        TextButton(
          onPressed: () => setState(() => forceShow.add(key)),
          child: const Text('إظهار', style: TextStyle(fontSize: 12)),
        ),
      ],
    ),
  );

  /// كل طبقات الشارت وإعداداته في قائمة واحدة مرتبة (بتصميم موحّد مع لوحة المؤشرات ومنصة الشارت).
  void _showLayers() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void upd(VoidCallback f) {
            setState(f);
            setSheet(() {});
          }

          Widget head(String t, String sub, IconData i) => Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Row(
              children: [
                Icon(i, size: 17, color: AppColors.gold),
                const SizedBox(width: 6),
                Text(
                  t,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 10.5,
                    ),
                  ),
                ),
              ],
            ),
          );

          // بطاقة طبقة متوهجة مع مفتاح تشغيل متحرك (مطابقة لبطاقات المؤشرات)
          Widget tile(
            IconData icon,
            String name,
            String sub,
            bool on,
            VoidCallback toggle,
          ) => AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              gradient: on
                  ? const LinearGradient(
                      colors: [Color(0xFF241F12), AppColors.card],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    )
                  : null,
              color: on ? null : AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: on ? AppColors.gold : AppColors.border,
                width: on ? 1.4 : 0.8,
              ),
              boxShadow: on
                  ? [
                      BoxShadow(
                        color: AppColors.gold.withOpacity(0.15),
                        blurRadius: 12,
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => upd(toggle),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: on
                                  ? AppColors.gold.withOpacity(0.18)
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: on
                                    ? AppColors.gold.withOpacity(0.5)
                                    : AppColors.border,
                                width: 0.7,
                              ),
                            ),
                            child: Icon(
                              icon,
                              size: 15,
                              color: on ? AppColors.gold : AppColors.muted,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: on ? AppColors.gold : AppColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          // مفتاح تشغيل صغير متحرك
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 34,
                            height: 19,
                            padding: const EdgeInsets.all(2),
                            alignment: on
                                ? AlignmentDirectional.centerStart
                                : AlignmentDirectional.centerEnd,
                            decoration: BoxDecoration(
                              color: on ? AppColors.gold : AppColors.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: on ? AppColors.gold : AppColors.border,
                              ),
                            ),
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: on ? AppColors.onAccent : AppColors.muted,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: on
                                ? AppColors.text.withOpacity(0.85)
                                : AppColors.muted,
                            fontSize: 10.5,
                            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );

          Widget grid(List<Widget> c) => GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.25,
            children: c,
          );

          final st = context.read<AppState>();
          final onIndCount = _indicators(st).where((x) => x.on).length;
          final activeLayerCount = [
            layers.vol,
            layers.algo,
            layers.fc,
            layers.pats,
            layers.sr,
            layers.ema,
            layers.zones,
            layers.levels,
            layers.vp,
            layers.poc,
            layers.vwap,
            layers.fib,
            layers.ce,
            st.settings.extraSameDir,
          ].where((b) => b).length;

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.80,
            maxChildSize: 0.95,
            builder: (_, ctl) => ListView(
              controller: ctl,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.layers_rounded,
                      size: 22,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'طبقات الشارت',
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'مشغّل: $activeLayerCount',
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (activeLayerCount > 0)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 30),
                        ),
                        onPressed: () => upd(() {
                          layers
                            ..vol = false
                            ..algo = false
                            ..fc = false
                            ..pats = false
                            ..sr = false
                            ..ema = false
                            ..zones = false
                            ..levels = false
                            ..vp = false
                            ..poc = false
                            ..vwap = false
                            ..fib = false
                            ..ce = false;
                        }),
                        child: const Text(
                          'إطفاء الكل',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${st.symbol.code} • ${st.tf.toUpperCase()} — خصّص مظهر الشارت والمستويات والأدوات المساعدة.',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                // بطاقة الانتقال السريع إلى لوحة المؤشرات
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF241F12), AppColors.card],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withOpacity(0.65),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.gold.withOpacity(0.10),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _showIndicators();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.gold.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.auto_graph_rounded,
                                color: AppColors.gold,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'المؤشرات والتوصيات',
                                    style: TextStyle(
                                      color: AppColors.text,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    'King، W، EPRO، FR، الإجماع وغيرها — المشغّل الآن: $onIndCount',
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.gold.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: const Icon(
                                Icons.chevron_left_rounded,
                                color: AppColors.gold,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // أوضاع جاهزة بلمسة واحدة (مطابقة لأزرار الأوضاع الجاهزة في المؤشرات)
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (name, sub, icon, apply)
                        in <(String, String, IconData, VoidCallback)>[
                          (
                            'نظيف',
                            'شموع فقط',
                            Icons.cleaning_services_outlined,
                            () {
                              layers
                                ..ema = false
                                ..sr = false
                                ..zones = false
                                ..levels = false
                                ..vp = false
                                ..poc = false
                                ..vwap = false
                                ..fib = false
                                ..ce = false
                                ..pats = false
                                ..algo = false;
                            },
                          ),
                          (
                            'ترند',
                            'EMA + دعم',
                            Icons.trending_up_rounded,
                            () {
                              layers
                                ..ema = true
                                ..sr = true
                                ..zones = false
                                ..levels = false
                                ..vp = false
                                ..vwap = false
                                ..fib = false
                                ..ce = true;
                            },
                          ),
                          (
                            'مناطق',
                            'OB + Fib',
                            Icons.crop_square_rounded,
                            () {
                              layers
                                ..ema = false
                                ..sr = true
                                ..zones = true
                                ..levels = true
                                ..vp = false
                                ..vwap = false
                                ..fib = true
                                ..ce = false;
                            },
                          ),
                          (
                            'حجم',
                            'VP + VWAP',
                            Icons.stacked_bar_chart_rounded,
                            () {
                              layers
                                ..ema = false
                                ..sr = false
                                ..zones = false
                                ..levels = false
                                ..vp = true
                                ..vwap = true
                                ..vol = true
                                ..fib = false
                                ..ce = false;
                            },
                          ),
                        ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Material(
                            color: AppColors.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                              side: BorderSide(
                                color: AppColors.gold.withOpacity(0.45),
                                width: 0.9,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(11),
                              onTap: () => upd(apply),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 4,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(icon, size: 18, color: AppColors.gold),
                                    const SizedBox(height: 3),
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        color: AppColors.text,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      sub,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 9.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                head('شكل الشارت', 'نوع الرسم واللوحة السفلية', Icons.candlestick_chart_rounded),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withOpacity(0.35),
                      width: 0.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'نوع الشموع',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _seg(
                        const [
                          ('candle', 'شموع'),
                          ('ha', 'Heikin Ashi'),
                          ('line', 'خطي'),
                        ],
                        layers.type,
                        (v) => upd(() => layers.type = v),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'اللوحة السفلية',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _seg(
                        const [
                          ('rsi', 'RSI سريع (7)'),
                          ('macd', 'MACD'),
                          ('macd_fast', 'سريع مفلتر'),
                          ('or_flow', 'OR Flow'),
                          ('none', 'بدون'),
                        ],
                        layers.sub,
                        (v) => upd(() => layers.sub = v),
                      ),
                      if (layers.sub == 'macd_fast')
                        const Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: 4,
                            top: 6,
                          ),
                          child: Text(
                            'تجريبي 8/21/5: تقاطع فقط + اتجاه EMA50 + حد زخم ATR + تهدئة 5 شمعات؛ الأسهم لا تظهر على آخر شمعة غير مكتملة.',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                grid([
                  tile(
                    Icons.bar_chart_rounded,
                    'الحجم',
                    'أعمدة أسفل الشموع',
                    layers.vol,
                    () => layers.vol = !layers.vol,
                  ),
                  tile(
                    Icons.palette_outlined,
                    'AAB Algo',
                    'تلوين الشموع',
                    layers.algo,
                    () => layers.algo = !layers.algo,
                  ),
                  tile(
                    Icons.auto_awesome_outlined,
                    'توقع الشمعة',
                    'الشمعة القادمة',
                    layers.fc,
                    () => layers.fc = !layers.fc,
                  ),
                  tile(
                    Icons.text_fields_rounded,
                    'أنماط الشموع',
                    'أسماء النماذج',
                    layers.pats,
                    () => layers.pats = !layers.pats,
                  ),
                ]),
                head('خطوط ومستويات', 'الدعوم والسيولة والمتوسطات', Icons.straighten_rounded),
                grid([
                  tile(
                    Icons.align_vertical_center_rounded,
                    'الدعم والمقاومة',
                    'المستويات المهمة',
                    layers.sr,
                    () => layers.sr = !layers.sr,
                  ),
                  tile(
                    Icons.show_chart_rounded,
                    'EMA 20/50/200',
                    'المتوسطات',
                    layers.ema,
                    () => layers.ema = !layers.ema,
                  ),
                  tile(
                    Icons.crop_square_rounded,
                    'OB / FVG',
                    'مناطق وفجوات',
                    layers.zones,
                    () => layers.zones = !layers.zones,
                  ),
                  tile(
                    Icons.schedule_rounded,
                    'مستويات اليوم',
                    'PDH/PDL والجلسات',
                    layers.levels,
                    () => layers.levels = !layers.levels,
                  ),
                  tile(
                    Icons.stacked_bar_chart_rounded,
                    'Volume Profile',
                    'مناطق الحجم',
                    layers.vp,
                    () => layers.vp = !layers.vp,
                  ),
                  tile(
                    Icons.show_chart_rounded,
                    'POC',
                    'مستوى أعلى حجم تداول',
                    layers.poc,
                    () => layers.poc = !layers.poc,
                  ),
                  tile(
                    Icons.timeline_rounded,
                    'VWAP',
                    'متوسط مرجّح بالحجم',
                    layers.vwap,
                    () => layers.vwap = !layers.vwap,
                  ),
                  tile(
                    Icons.percent_rounded,
                    'Fibonacci',
                    'نسب التصحيح',
                    layers.fib,
                    () => layers.fib = !layers.fib,
                  ),
                  tile(
                    Icons.exit_to_app_rounded,
                    'Chandelier Exit',
                    'وقف متحرك',
                    layers.ce,
                    () => layers.ce = !layers.ce,
                  ),
                ]),
                head('خيارات الصفقات', 'إعدادات الإشارات الإضافية', Icons.tune_rounded),
                grid([
                  tile(
                    Icons.add_circle_outline_rounded,
                    'إشارات بعد TP1',
                    'نفس الاتجاه «+»',
                    st.settings.extraSameDir,
                    () {
                      st.setEngineOptions(
                        extraSameDir: !st.settings.extraSameDir,
                      );
                    },
                  ),
                ]),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    _saveLayersIfChanged();
    final s = st.signal;
    final mk = '${st.symbol.code}|${st.tf}';
    final auto = st.settings.autoHideWeak;
    final hideAab =
        auto &&
        st.aabHealthNow?.light == 'red' &&
        !forceShow.contains('AAB|$mk');
    final hideAlka =
        auto &&
        st.alkaHealthNow?.light == 'red' &&
        !forceShow.contains('Alka|$mk');
    final hideDm =
        auto && st.dmHealth?.light == 'red' && !forceShow.contains('DM|$mk');
    final hideSt =
        auto && st.stHealthNow?.light == 'red' && !forceShow.contains('ST|$mk');
    final hideKm =
        auto && st.kmHealthNow?.light == 'red' && !forceShow.contains('KM|$mk');
    final hideSm =
        auto && st.smHealthNow?.light == 'red' && !forceShow.contains('SM|$mk');
    final hideMp =
        auto && st.mpHealth?.light == 'red' && !forceShow.contains('Mp|$mk');
    final hideMp2 =
        auto && st.mpHealth?.light == 'red' && !forceShow.contains('Mp2|$mk');
    final hidePrime =
        auto && st.mpHealth?.light == 'red' && !forceShow.contains('Prime|$mk');
    final hideZero =
        auto && st.zeroHealth?.light == 'red' && !forceShow.contains('0.1|$mk');
    final hideAll =
        auto &&
        st.allHealthNow?.light == 'red' &&
        !forceShow.contains('ALL|$mk');
    final eff = layers.copyWith(
      sigs: layers.sigs && !hideAab,
      alka: layers.alka && !hideAlka,
      all: layers.all && !hideAll,
      zero: layers.zero && !hideZero,
      mp: layers.mp && !hideMp,
      mp2: layers.mp2 && !hideMp2,
      prime: layers.prime && !hidePrime,
      sm: layers.sm && !hideSm,
      km: layers.km && !hideKm,
      dm: layers.dm && !hideDm,
      st: layers.st && !hideSt,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAlerts(st, eff));
    if (layers.zz)
      WidgetsBinding.instance.addPostFrameCallback((_) => ensureZ(st));
    if (layers.za) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ensureZa(st).then((changed) {
          if (changed && mounted) setState(() {});
        });
      });
    }
    // الوضع الأفقي (قلب الشاشة): الشارت وحده يملأ الشاشة مثل TradingView
    final land = MediaQuery.orientationOf(context) == Orientation.landscape;
    final fs = full || land;
    if (land != _wasLand) {
      _wasLand = land;
      SystemChrome.setEnabledSystemUIMode(
        land ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
    return Column(
      children: [
        // صف 1: الرمز والسعر + أدوات (قراءة، مقارنة، طبقات، شاشة كاملة)
        if (!land)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 0.6),
              ),
            ),
            child: Row(
              children: [
                const _CompactSymbol(),
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: st.liveStatus == 'live'
                        ? AppColors.up
                        : AppColors.gold,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color:
                            (st.liveStatus == 'live'
                                    ? AppColors.up
                                    : AppColors.gold)
                                .withOpacity(0.6),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // مجموعة الأدوات في شريط واحد قابل للتمرير أفقياً على الشاشات الضيقة
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: AppColors.border, width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _iconTool(
                              Icons.auto_graph_rounded,
                              'قراءة الشارت',
                              () => _showReading(st),
                              primary: true,
                            ),
                            const ZButton(),
                            Builder(
                              builder: (_) {
                                final activeCount = _indicators(st)
                                    .where((x) => x.on)
                                    .length;
                                return _iconTool(
                                  Icons.tune_rounded,
                                  'المؤشرات',
                                  _showIndicators,
                                  on: activeCount > 0,
                                  badge: activeCount,
                                );
                              },
                            ),
                            Container(
                              width: 0.8,
                              height: 18,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              color: AppColors.border,
                            ),
                            _iconTool(
                              Icons.leaderboard_outlined,
                              'مقارنة المؤشرات',
                              () => _showBench(st),
                            ),
                            _iconTool(
                              Icons.calculate_outlined,
                              'حاسبة اللوت',
                              () => showLotCalc(context, st),
                            ),
                            _iconTool(
                              Icons.align_vertical_center_rounded,
                              'الدعم والمقاومة',
                              () => setState(() => layers.sr = !layers.sr),
                              on: layers.sr,
                            ),
                            _iconTool(
                              Icons.layers_outlined,
                              'الطبقات',
                              _showLayers,
                            ),
                            Container(
                              width: 0.8,
                              height: 18,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              color: AppColors.border,
                            ),
                            _iconTool(
                              Icons.screen_rotation_rounded,
                              'قلب الشاشة',
                              () => _rotate(true),
                            ),
                            _iconTool(
                              full
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              full ? 'إظهار الأدوات' : 'شاشة كاملة',
                              () {
                                setState(() => full = !full);
                                st.setChartFull(full);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (!fs)
          // صف 2: الأُطر الزمنية | المؤشرات (مع لون حالتها)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 5, 8, 3),
            child: Container(
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border, width: 0.7),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    for (final t in AppState.timeframes.reversed)
                      Expanded(child: _tfItem(st, t)),
                  ],
                ),
              ),
            ),
          ),
        if (!fs) _activeIndicatorsBar(st),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: NativeChart(
                  candles: st.candles,
                  signal: s,
                  forecast: st.forecast,
                  algo: st.algo,
                  elgo: st.elgo,
                  dResult: st.dResult,
                  gfResult: layers.gf ? st.gfResult : null,
                  trResult: st.trResult,
                  an0Result: st.an0Result,
                  loResult: st.loResult,
                  quantumResult: st.quantumResult,
                  smcResult: layers.or ? st.smcResult : null,
                  orFlowResult: layers.orFlow ? st.orFlowResult : null,
                  alka: st.alkaV,
                  zero: st.zeroV ?? st.zero,
                  mpR: st.mpV ?? st.mpR,
                  mp2R: st.mp2V ?? st.mp2R,
                  primeR: st.primeV ?? st.primeR,
                  smR: st.smView,
                  kmR: st.kmV,
                  dmR: st.dmR,
                  stR: st.stV,
                  starR: st.starV,
                  ltR: st.ltR,
                  pqR: st.pqV,
                  akR: st.akR,
                  qR: st.qR,
                  kingR: st.kingR,
                  mtfR: st.mtfR,
                  fastR: st.fastR,
                  fzR: st.fzR,
                  voteR: st.voteR,
                  zMarks: layers.zz ? zChartMarks(st) : null,
                  zRes: layers.zz ? zResultFor(st) : null,
                  zaMarks: layers.za ? zaChartMarks(st) : null,
                  rsiMarks: [
                    if (layers.rsiGrade7)
                      ...rsiGradeMarks(st.candles, prefix: 'S'),
                  ],
                  allR: st.allV,
                  repaint: st.liveTick,
                  sym: st.symbol,
                  tf: st.tf,
                  higher: st.htf,
                  daily: st.daily,
                  layers: eff,
                  onSelect: (i) => setState(() => sel = i),
                ),
              ),
              // لوحة الاتجاهات (مثل DTC) عند تشغيل SM
              if ((eff.sm || eff.km || eff.dm) && st.board.isNotEmpty)
                Positioned(
                  top: 60,
                  left: 6,
                  child: IgnorePointer(child: _TrendBoard(board: st.board)),
                ),
              if (eff.q && st.qR != null && !land)
                Positioned(
                  bottom: 26,
                  left: 6,
                  child: IgnorePointer(child: _QCard(st: st)),
                ),
              if (land)
                Positioned(
                  top: 6,
                  right: 70,
                  child: _LandBar(
                    st: st,
                    onExit: () => _rotate(false),
                    onLayers: _showLayers,
                    onInds: _showIndicators,
                  ),
                ),
            ],
          ),
        ),
        // الشاشة الكاملة: الشارت وحده بدون أي أشرطة
        if (!fs && st.forecast != null) ...[
          if (sel != null && sel! < st.candles.length)
            _candlePanel(st, sel!)
          else if (!fs)
            _forecastBar(st.forecast!, st.symbol),
          if (hideAll && layers.all)
            _hiddenNotice('ALL', st.allHealthNow!, 'ALL|$mk'),
          if (hideDm && layers.dm) _hiddenNotice('DM', st.dmHealth!, 'DM|$mk'),
          if (hideSt && layers.st)
            _hiddenNotice('ST', st.stHealthNow!, 'ST|$mk'),
          if (hideKm && layers.km)
            _hiddenNotice('KM', st.kmHealthNow!, 'KM|$mk'),
          if (hideSm && layers.sm)
            _hiddenNotice('SM', st.smHealthNow!, 'SM|$mk'),
          if (hideMp && layers.mp) _hiddenNotice('Mp', st.mpHealth!, 'Mp|$mk'),
          if (hideMp2 && layers.mp2)
            _hiddenNotice('Mp2', st.mpHealth!, 'Mp2|$mk'),
          if (hideZero && layers.zero)
            _hiddenNotice('0.1', st.zeroHealth!, '0.1|$mk'),
          if (hideAlka && layers.alka)
            _hiddenNotice('Alka', st.alkaHealthNow!, 'Alka|$mk'),
          if (hideAab && layers.sigs)
            _hiddenNotice('AAB', st.aabHealthNow!, 'AAB|$mk'),
          if (layers.zz) const ZBar(),
          ..._bars(st, eff, showAab: !(hideAab && layers.sigs)),
        ] else if (!fs && st.forecast == null && s != null)
          _bottomBar(s, st.symbol),
      ],
    );
  }

  /// أشرطة القرار مجمّعة: الصفقة نفسها من أكثر من مؤشر = شريط واحد يذكرهم كلهم،
  /// والمؤشرات المنتظرة كلها في سطر واحد صغير — حتى يبقى الشارت كبيراً.
  List<Widget> _bars(AppState st, ChartLayers eff, {bool showAab = true}) {
    final e = <(String, Decision, String?)>[];
    if (eff.star && st.starV != null) {
      final r = st.starV!;
      final d = r.res.decision;
      var n = 0;
      final oi = r.res.signals.lastIndexWhere((x) => x.exitI < 0);
      if (d.state == 1 && oi >= 0)
        n = r.of(r.res.signals[oi].i, r.res.signals[oi].dir);
      if (d.state == 2 && r.res.pending.isNotEmpty)
        n = r.of(r.res.pending.first.i, r.res.pending.first.dir);
      e.add((d.state == 0 ? 'نجوم' : 'نجوم $n/3', d, null));
    }
    if (eff.king && st.kingR != null)
      e.add(('King', st.kingR!.res.decision, null));
    if (eff.aiak && st.akR != null) e.add(('AK', st.akR!.decision, null));
    if (eff.mtf && st.mtfR != null) e.add(('MTF', st.mtfR!.decision, null));
    if (eff.fast && st.fastR != null) e.add(('Fast', st.fastR!.decision, null));
    if (eff.vote && st.voteR != null)
      e.add(('الإجماع', st.voteR!.decision, null));
    if (eff.pq && st.pqV != null) e.add(('PQ', st.pqV!.decision, null));
    if (eff.lt) e.add(_ltEntry(st));
    final fam = <(String, AllResult)>[
      if (eff.km && st.kmV != null) ('KM', st.kmV!),
      if (eff.dm && st.dmR != null) ('DM', st.dmR!),
      if (eff.st && st.stV != null) ('ST', st.stV!.res),
      if (eff.sm && st.smView != null) ('SM', st.smView!),
      if (eff.mp && st.mpR != null) ('Mp', st.mpR!),
      if (eff.mp2 && st.mp2R != null) ('Mp2', st.mp2R!),
      if (eff.prime && st.primeR != null) ('Prime', st.primeR!),
    ];
    for (final (t, r) in fam) {
      e.add((t, r.decision, null));
    }
    if (eff.all && st.allV != null) e.add(('ALL', st.allV!.decision, null));
    if (eff.zero && st.zero != null) e.add(('0.1', st.zero!.decision, null));
    if (eff.alka && st.alkaV != null) e.add(('Alka', st.alkaV!.decision, null));
    final anyInd =
        eff.lo ||
        eff.d ||
        eff.all ||
        eff.alka ||
        eff.mp ||
        eff.mp2 ||
        eff.prime ||
        eff.zero ||
        eff.sm ||
        eff.km ||
        eff.dm ||
        eff.st ||
        eff.star ||
        eff.lt ||
        eff.pq ||
        eff.king ||
        eff.aiak ||
        eff.mtf ||
        eff.fast ||
        eff.fz ||
        eff.vote ||
        eff.tz;
    if (showAab && st.forecast != null && (eff.sigs || !anyInd))
      e.add(('AAB', st.forecast!.decision, null));

    // تجميع الصفقات المتطابقة
    final groups = <String, (List<String>, Decision)>{};
    final waiting = <(String, String?)>[];
    for (final (t, d, w) in e) {
      if (d.state == 0) {
        waiting.add((t, w));
        continue;
      }
      final k = '${d.state}|${d.dir}|${st.symbol.fmt(d.entry)}';
      final g = groups[k];
      if (g == null) {
        groups[k] = ([t], d);
      } else {
        g.$1.add(t);
      }
    }
    // زر فحص الصفقة داخل الشريط نفسه (بدل زر كامل العرض)
    final open = _openTrades(st, eff);
    // صفقتان مفتوحتان باتجاهين متعاكسين: الأحدث تغلب (الأقدم انعكست) — لا نعرض قرارين متناقضين
    final nd = _newestOpenDir(st, eff);
    if (nd != 0)
      groups.removeWhere((k, g) => g.$2.state == 1 && g.$2.dir != nd);
    final price = st.candles.isEmpty ? double.nan : st.candles.last.close;
    VoidCallback? checkFor(Decision d) {
      if (d.state != 1) return null;
      for (final (t, sg) in open) {
        if (sg.dir == d.dir &&
            st.symbol.fmt(sg.entry) == st.symbol.fmt(d.entry)) {
          return () => _showTradeCheck(st, t, sg);
        }
      }
      return null;
    }

    return [
      for (final g in groups.values)
        _decisionBar(
          g.$2,
          st.symbol,
          tag: g.$1.join(' · '),
          price: price,
          onCheck: checkFor(g.$2),
        ),
      if (waiting.isNotEmpty) _waitLine(waiting),
    ];
  }

  /// سطر واحد صغير للمؤشرات التي لا صفقة لها الآن.
  Widget _waitLine(List<(String, String?)> w) {
    final spans = <InlineSpan>[];
    for (final (i, (t, why)) in w.indexed) {
      if (i > 0)
        spans.add(
          const TextSpan(
            text: '  •  ',
            style: TextStyle(color: AppColors.border),
          ),
        );
      // عزل كل عنصر (الاسم + السبب) حتى لا يختلط ترتيب العربي والإنجليزي بين المؤشرات
      spans.add(
        TextSpan(
          text: '\u2067$t',
          style: const TextStyle(
            color: AppColors.gold,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
      spans.add(
        TextSpan(
          text: why != null ? ' ($why)\u2069' : '\u2069',
          style: const TextStyle(color: AppColors.muted),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.hourglass_empty_rounded,
            size: 13,
            color: AppColors.muted,
          ),
          const SizedBox(width: 5),
          const Text(
            'انتظار: ',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(children: spans),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  /// أول صفقة مفتوحة في المؤشرات المشغّلة (للزر "افحص صفقتي").
  /// كل الصفقات المفتوحة لأول مؤشر مشغّل عنده صفقة (مع محركين: قد تكون شراء + بيع).
  /// اتجاه أحدث صفقة مفتوحة في كل المؤشرات المشغّلة (0 = لا يوجد).
  int _newestOpenDir(AppState st, ChartLayers eff) {
    final all = <List<PastSignal>?>[
      if (eff.star) st.starV?.res.signals,
      if (eff.king) st.kingR?.res.signals,
      if (eff.aiak) st.akR?.signals,
      if (eff.pq) st.pqV?.signals,
      if (eff.mtf) st.mtfR?.signals,
      if (eff.fast) st.fastR?.signals,
      if (eff.vote) st.voteR?.signals,
      if (eff.km) st.kmV?.signals,
      if (eff.dm) st.dmR?.signals,
      if (eff.st) st.stV?.res.signals,
      if (eff.sm) st.smView?.signals,
      if (eff.mp) st.mpR?.signals,
      if (eff.mp2) st.mp2R?.signals,
      if (eff.prime) st.primeR?.signals,
      if (eff.all) st.allV?.signals,
      if (eff.zero) st.zero?.signals,
      if (eff.alka) st.alkaV?.signals,
    ];
    var bi = -1, bd = 0;
    for (final l in all) {
      for (final x in l ?? const <PastSignal>[]) {
        if (x.exitI < 0 && x.i > bi) {
          bi = x.i;
          bd = x.dir;
        }
      }
    }
    return bd;
  }

  List<(String, PastSignal)> _openTrades(AppState st, ChartLayers eff) {
    final l = <(String, List<PastSignal>?)>[
      if (eff.star) ('نجوم', st.starV?.res.signals),
      if (eff.king) ('King', st.kingR?.res.signals),
      if (eff.aiak) ('AK', st.akR?.signals),
      if (eff.pq) ('PQ', st.pqV?.signals),
      if (eff.lt && st.tf == '1d') ('LT', st.ltR?.signals),
      if (eff.km) ('KM', st.kmV?.signals),
      if (eff.dm) ('DM', st.dmR?.signals),
      if (eff.st) ('ST', st.stV?.res.signals),
      if (eff.sm) ('SM', st.smView?.signals),
      if (eff.mp) ('Mp', st.mpR?.signals),
      if (eff.mp2) ('Mp2', st.mp2R?.signals),
      if (eff.prime) ('Prime', st.primeR?.signals),
      if (eff.all) ('ALL', st.allV?.signals),
      if (eff.zero) ('0.1', st.zero?.signals),
      if (eff.alka) ('Alka', st.alkaV?.signals),
    ];
    for (final (t, sg) in l) {
      final open = [
        for (final x in sg ?? const <PastSignal>[])
          if (x.exitI < 0) (t, x),
      ];
      if (open.isNotEmpty) return open;
    }
    return const [];
  }

  /// تنبيه فوري: أول ما تظهر إشارة جديدة (عند إغلاق الشمعة) في أي مؤشر مشغّل — اهتزاز + شريط تنبيه.
  final Set<String> _seenSig = {};
  String _seenMk = '';
  DateTime _seenAt = DateTime(2000);
  void _checkAlerts(AppState st, ChartLayers eff) {
    final n = st.candles.length;
    if (n < 3) return;
    final mk = '${st.symbol.code}|${st.tf}';
    if (mk != _seenMk) _seenAt = DateTime.now();
    _seenMk = mk;
    // أول ثوانٍ بعد تغيير الرمز/الفريم: نسجّل الإشارات الموجودة بدون تنبيه (حتى تكتمل البيانات)
    final first =
        st.loading || DateTime.now().difference(_seenAt).inSeconds < 8;
    final l = <(String, List<PastSignal>?, List<PendingSetup>?)>[
      if (eff.king) ('King', st.kingR?.res.signals, st.kingR?.res.pending),
      if (eff.star) ('نجوم', st.starV?.res.signals, st.starV?.res.pending),
      if (eff.aiak) ('AK', st.akR?.signals, st.akR?.pending),
      if (eff.pq) ('PQ', st.pqV?.signals, st.pqV?.pending),
      if (eff.sm) ('SM', st.smView?.signals, st.smView?.pending),
      if (eff.st) ('ST', st.stV?.res.signals, st.stV?.res.pending),
      if (eff.km) ('KM', st.kmV?.signals, st.kmV?.pending),
      if (eff.mp) ('Mp', st.mpR?.signals, st.mpR?.pending),
      if (eff.mp2) ('Mp2', st.mp2R?.signals, st.mp2R?.pending),
      if (eff.prime) ('Prime', st.primeR?.signals, st.primeR?.pending),
      if (eff.sigs) ('AAB', st.forecast?.signals, st.forecast?.pending),
    ];
    final fresh = <String>[];
    for (final (name, sg, pd) in l) {
      for (final x in sg ?? const <PastSignal>[]) {
        if (x.exitI >= 0 || x.i < n - 3) continue;
        if (_seenSig.add('$mk|$name|s|${x.i}|${x.dir}') && !first) {
          fresh.add(
            '$name: ${x.dir > 0 ? 'شراء' : 'بيع'} الآن عند ${st.symbol.fmt(x.entry)}',
          );
        }
      }
      for (final p in pd ?? const <PendingSetup>[]) {
        if (p.i < n - 3) continue;
        if (_seenSig.add('$mk|$name|p|${p.i}|${p.dir}') && !first) {
          fresh.add(
            '$name: ${p.dir > 0 ? 'شراء' : 'بيع'} عند ${p.dir > 0 ? 'اختراق' : 'كسر'} ${st.symbol.fmt(p.trigger)}',
          );
        }
      }
    }
    final elgo = st.elgo;
    if (eff.elgo && elgo != null) {
      for (final x in elgo.signals) {
        if (x.i < n - 3 || x.i >= n - 1) continue;
        if (_seenSig.add('$mk|Edge Algo|${x.i}|${x.dir}') && !first) {
          fresh.add(
            'Edge Algo: ${x.dir > 0 ? 'شراء' : 'بيع'} الآن عند ${st.symbol.fmt(x.entry)}',
          );
        }
      }
    }
    final dResult = st.dResult;
    if (eff.d && dResult != null) {
      for (final trade in dResult.trades) {
        if (trade.i < n - 3 || trade.i >= n - 1) continue;
        if (_seenSig.add('$mk|D|${trade.i}|${trade.dir}') && !first) {
          fresh.add(
            'D: ${trade.dir > 0 ? 'شراء' : 'بيع'} مؤكد عند ${st.symbol.fmt(trade.entry)} • وقف وهدفان ATR',
          );
        }
      }
    }
    final loResult = st.loResult;
    if (eff.lo && loResult != null) {
      for (final trade in loResult.trades) {
        if (trade.i < n - 3 || trade.i >= n - 1) continue;
        if (_seenSig.add('$mk|LO|${trade.i}|${trade.dir}') && !first) {
          fresh.add(
            'LO: ${trade.dir > 0 ? 'شراء' : 'بيع'} بعد سحب السيولة عند ${st.symbol.fmt(trade.entry)}',
          );
        }
      }
    }
    if (fresh.isEmpty || !mounted) return;
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 90),
          backgroundColor: AppColors.card,
          duration: const Duration(seconds: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.gold),
          ),
          content: Row(
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: AppColors.gold,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إشارة جديدة — ${st.symbol.code} ${st.tf.toUpperCase()}\n${fresh.take(3).join('\n')}',
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  void _showTradeCheck(AppState st, String tag, PastSignal sg) {
    final r = checkTrade(st.candles, sg);
    if (r == null) return;
    String fr(double x) => '${x >= 0 ? '+' : ''}${x.toStringAsFixed(2)}R';
    final (col, title, odds) = switch (r.state) {
      'strong' => (
        AppColors.up,
        '🟢 زخم قوي — خليها تجري',
        'تاريخياً (ذهب 10 سنوات): النصف الباقي وصل +1R أو أكثر في ~1 من كل 4 صفقات بهذا الوضع، ومتوسطه ~+0.8R',
      ),
      'weak' => (
        AppColors.down,
        '🔴 الحركة تضعف',
        'تاريخياً (ذهب 10 سنوات): النصف الباقي وصل +1R في ~1 من كل 10، ومتوسطه ~+0.3R — الوقف المتحرك يحمي ربحك، ويمكنك تأمينه يدوياً',
      ),
      'normal' => (
        AppColors.gold,
        '🟡 عادية',
        'تاريخياً (ذهب 10 سنوات): النصف الباقي وصل +1R في ~1 من كل 6، ومتوسطه ~+0.5R',
      ),
      _ => (
        AppColors.muted,
        '⏳ لم يتحقق TP1 بعد',
        'الوقف الأصلي ما زال قائماً. بعد TP1 يُغلق النصف ويصبح الوقف عند الدخول، ويظهر هنا تقييم الاستمرار',
      ),
    };
    final board = st.board;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'فحص الصفقة — $tag ${sg.dir > 0 ? 'شراء' : 'بيع'}${tag == 'نجوم' && st.starR != null ? ' ${'★' * st.starR!.of(sg.i, sg.dir)}${'☆' * (3 - st.starR!.of(sg.i, sg.dir))}' : ''}',
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _kv(
                      'الآن',
                      fr(r.nowR),
                      r.nowR >= 0 ? AppColors.up : AppColors.down,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _kv(
                      r.tp1Hit ? 'مضمون (لو ضُرب الوقف)' : 'أقصى خسارة',
                      fr(r.securedR),
                      r.securedR >= 0 ? AppColors.up : AppColors.down,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: col.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: col.withOpacity(0.7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: col,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      odds,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              if (r.reasons.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final (pos, t) in r.reasons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(
                          pos
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          size: 16,
                          color: pos ? AppColors.up : AppColors.down,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            t,
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (board.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final e in board.entries)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: e.value == sg.dir
                                ? AppColors.up
                                : AppColors.down,
                          ),
                        ),
                        child: Text(
                          '${e.key.toUpperCase()} ${e.value == sg.dir ? 'مع صفقتك' : 'ضدها'}',
                          style: TextStyle(
                            color: e.value == sg.dir
                                ? AppColors.up
                                : AppColors.down,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'تقدير من التاريخ وليس ضماناً — الوقف المتحرك يبقى الحماية الأساسية.',
                style: TextStyle(color: AppColors.muted, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v, Color col) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          v,
          textDirection: TextDirection.ltr,
          style: TextStyle(
            color: col,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  /// سطر حالة LT في لوحة المؤشرات.
  String _ltStatus(AppState st) {
    final d = st.tf == '1d' ? st.candles : st.daily;
    if (d == null) return 'تحميل الشموع اليومية…';
    if (d.length < 230) return 'يحتاج 230 يوماً (المتاح ${d.length})';
    final r = st.ltR;
    if (r == null) return 'تحميل الشموع اليومية…';
    final oi = r.signals.lastIndexWhere((x) => x.exitI < 0);
    if (oi >= 0) {
      final s = r.signals[oi];
      final px = st.candles.isEmpty ? s.entry : st.candles.last.close;
      final p = (px / s.entry - 1) * 100;
      return 'صفقة ${r.sources[oi]} مفتوحة ${p >= 0 ? '+' : ''}${p.toStringAsFixed(1)}%';
    }
    return ltUptrend(d)
        ? 'لا صفقة — السوق صاعد، انتظر'
        : 'لا صفقة — تحت متوسط 200 (لا شراء)';
  }

  /// LT كمدخل لأشرطة القرار: (الاسم، القرار، سبب الانتظار).
  (String, Decision, String?) _ltEntry(AppState st) {
    const none = Decision(
      0,
      0,
      double.nan,
      double.nan,
      double.nan,
      double.nan,
      '',
      '',
    );
    final r = st.ltR;
    if (r == null) return ('LT', none, _ltStatus(st));
    final d = r.decision;
    if (d.state != 0) {
      final oi = r.signals.lastIndexWhere((x) => x.exitI < 0);
      return ('LT ${oi >= 0 ? r.sources[oi] : ''}'.trim(), d, null);
    }
    final up = ltUptrend(st.tf == '1d' ? st.candles : (st.daily ?? const []));
    return (
      'LT',
      none,
      up ? 'فوق متوسط 200 يوم — انتظر شراء' : 'تحت متوسط 200 يوم — لا شراء',
    );
  }

  Widget _forecastBar(Forecast f, MarketSymbol sym) {
    final items = <Widget>[];
    if (f.indicators.isNotEmpty) {
      final upN = f.indicators.where((e) => e.bias > 0).length;
      final dnN = f.indicators.where((e) => e.bias < 0).length;
      items.add(
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => _showPanel(f),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.speed_rounded, size: 17, color: AppColors.gold),
              const SizedBox(width: 5),
              const Icon(
                Icons.arrow_upward_rounded,
                size: 13,
                color: AppColors.up,
              ),
              Tag('$upN', color: AppColors.up),
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_downward_rounded,
                size: 13,
                color: AppColors.down,
              ),
              Tag('$dnN', color: AppColors.down),
            ],
          ),
        ),
      );
    }
    final st = context.read<AppState>();
    final inds = _indicators(st);
    final on = inds.where((x) => x.on).toList();
    items.add(const SizedBox(width: 8));
    // زر واحد يذكر المؤشرات المشغّلة (كل اسم بلون حالته) ويفتح لوحة كل المؤشرات
    items.add(Expanded(child: _indButton(on)));
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 0.6)),
      ),
      child: Row(children: items),
    );
  }

  void _showPanel(Forecast f) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, ctl) => ListView(
          controller: ctl,
          padding: const EdgeInsets.all(14),
          children: [
            const Text(
              'لوحة المؤشرات الآن',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'تُقبل التوصية فقط عندما يتوافق 60% إلى 90% من المؤشرات مع اتجاهها. '
              'التوافق الكامل 100% غالباً يعني أن الحركة انتهت والدخول متأخر.',
              style: TextStyle(color: AppColors.muted, fontSize: 11),
            ),
            const SizedBox(height: 10),
            for (final e in f.indicators)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${e.fired ? '⚡ ' : ''}${e.name}',
                            style: const TextStyle(
                              color: AppColors.text,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          e.bias > 0
                              ? '▲ صاعد'
                              : e.bias < 0
                              ? '▼ هابط'
                              : '— محايد',
                          style: TextStyle(
                            color: e.bias > 0
                                ? AppColors.up
                                : e.bias < 0
                                ? AppColors.down
                                : AppColors.muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      e.how,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            const Text(
              '⚡ = أعطى المؤشر إشارة دخول في آخر 3 شموع',
              style: TextStyle(color: AppColors.muted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  /// القرار الوحيد في شاشة الشارت (من محرك التوصيات المقاس).
  Widget _decisionBar(
    Decision d,
    MarketSymbol sym, {
    String tag = '',
    String? waitText,
    double price = double.nan,
    VoidCallback? onCheck,
  }) {
    if (d.state == 0) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            if (tag.isNotEmpty) ...[
              Tag(tag, color: AppColors.gold),
              const SizedBox(width: 8),
            ],
            const Icon(
              Icons.hourglass_empty_rounded,
              size: 14,
              color: AppColors.muted,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                waitText ?? 'انتظار — لا توجد إشارة مكتملة الشروط',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final col = d.dir > 0
        ? AppColors.up
        : d.dir < 0
        ? AppColors.down
        : AppColors.muted;
    final label =
        '${tag.isEmpty ? '' : '$tag '}${d.state == 0
            ? 'انتظار'
            : d.state == 1
            ? (d.dir > 0 ? 'شراء' : 'بيع')
            : d.state == 2
            ? '⏳ ${d.dir > 0 ? 'شراء' : 'بيع'}'
            : '⚡ يتكوّن'}';
    Widget item(String t, double v, Color c) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            Text(
              t,
              style: const TextStyle(color: AppColors.muted, fontSize: 10),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                v.isNaN ? '-' : sym.fmt(v),
                style: TextStyle(
                  color: c,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return InkWell(
      onTap: () => setState(() => why = !why),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(color: col.withOpacity(0.5), width: 1),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: col,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                      if (d.state == 1 && !price.isNaN)
                        Builder(
                          builder: (_) {
                            final risk = !d.risk.isNaN && d.risk > 0
                                ? d.risk
                                : (d.entry - d.sl).abs();
                            final r = risk > 0
                                ? (price - d.entry) * d.dir / risk
                                : double.nan;
                            if (r.isNaN) return const SizedBox.shrink();
                            return Container(
                              margin: const EdgeInsets.only(top: 3),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'الآن \u2066${r >= 0 ? '+' : ''}${r.toStringAsFixed(2)}R\u2069',
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  color: r >= 0
                                      ? const Color(0xFFB9F6CA)
                                      : const Color(0xFFFFCDD2),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (d.state == 1 || d.state == 2) ...[
                  item(
                    d.state == 2 ? 'دخول عند' : 'دخول',
                    d.entry,
                    AppColors.text,
                  ),
                  item('وقف', d.sl, AppColors.down),
                  item('TP1', d.tp1, AppColors.up),
                  item('TP2', d.tp2, AppColors.up),
                  if (onCheck != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onCheck,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.gold, width: 1),
                        ),
                        child: const Icon(
                          Icons.manage_search_rounded,
                          size: 17,
                          color: AppColors.gold,
                        ),
                      ),
                    )
                  else
                    Icon(
                      why
                          ? Icons.expand_more_rounded
                          : Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.muted,
                    ),
                ] else
                  Expanded(
                    child: Text(
                      d.title,
                      style: TextStyle(
                        color: col,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            if (why) ...[
              const SizedBox(height: 6),
              Text(
                d.state == 1 || d.state == 2 ? '${d.title} • ${d.why}' : d.why,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(TradeSignal s, MarketSymbol sym) {
    final col = dirColor(s.direction);
    final active = s.direction != Direction.neutral;
    Widget item(String t, String v, Color c) => Expanded(
      child: Column(
        children: [
          Text(t, style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              v,
              style: TextStyle(
                color: c,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: col.withOpacity(0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              dirLabel(s.direction),
              style: TextStyle(
                color: col,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (active) ...[
            item('دخول', sym.fmt(s.entry), AppColors.accent),
            item('وقف', sym.fmt(s.stopLoss), AppColors.down),
            item('TP1', sym.fmt(s.tp1), AppColors.up),
            item('TP2', sym.fmt(s.tp2), AppColors.up),
            item('TP3', sym.fmt(s.tp3), AppColors.up),
          ] else
            const Expanded(
              child: Text(
                'لا توجد صفقة — انتظر',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// زر الرمز المضغوط (يفتح قائمة الأسواق).
class _CompactSymbol extends StatelessWidget {
  const _CompactSymbol();
  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final c = st.candles;
    double? px, chg;
    if (c.isNotEmpty) {
      px = c.last.close;
      // التغيّر اليومي: من إغلاق اليوم السابق (اليومي) أو من افتتاح أول شمعة اليوم
      final d = st.daily;
      double? ref;
      if (d != null && d.length >= 2) {
        final today = c.last.time.toUtc();
        final lastD = d.last.time.toUtc();
        ref =
            (lastD.year == today.year &&
                lastD.month == today.month &&
                lastD.day == today.day)
            ? d[d.length - 2].close
            : d.last.close;
      } else {
        final day = c.last.time.toUtc().day;
        for (
          var q = c.length - 1;
          q >= 0 && c[q].time.toUtc().day == day;
          q--
        ) {
          ref = c[q].open;
        }
      }
      if (ref != null && ref > 0) chg = (px - ref) / ref * 100;
    }
    final col = (chg ?? 0) >= 0 ? AppColors.up : AppColors.down;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showSymbolSheet(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SymbolBadge(st.symbol.code, size: 30),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      st.symbol.code,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.text,
                        height: 1.1,
                      ),
                    ),
                    const Icon(
                      Icons.expand_more,
                      size: 16,
                      color: AppColors.muted,
                    ),
                  ],
                ),
                if (px != null)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          st.symbol.fmt(px),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: col,
                            height: 1.2,
                          ),
                        ),
                        if (chg != null) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 0.5,
                            ),
                            decoration: BoxDecoration(
                              color: col.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${chg >= 0 ? '+' : ''}${chg.toStringAsFixed(2)}%',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: col,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// لوحة اتجاهات الفريمات الكبيرة (مثل DTC) في سطر واحد صغير: 1H ▼ 4H ▼ 1D ▲
class _TrendBoard extends StatelessWidget {
  final Map<String, int> board;
  const _TrendBoard({required this.board});
  @override
  Widget build(BuildContext context) {
    Widget chip(String k, int v) {
      final col = v > 0
          ? AppColors.up
          : v < 0
          ? AppColors.down
          : AppColors.muted;
      return Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.fromLTRB(5, 1, 3, 1),
        decoration: BoxDecoration(
          color: AppColors.surface.withOpacity(0.95),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: col.withOpacity(0.8), width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              k.toUpperCase(),
              style: TextStyle(
                color: col,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Icon(
              v > 0
                  ? Icons.arrow_drop_up_rounded
                  : v < 0
                  ? Icons.arrow_drop_down_rounded
                  : Icons.remove_rounded,
              size: 15,
              color: col,
            ),
          ],
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final k in const ['1h', '4h', '1d'])
            if (board.containsKey(k)) chip(k, board[k]!),
        ],
      ),
    );
  }
}

/// شريط عائم صغير فوق الشارت في الوضع الأفقي: الرمز والسعر، الفريمات، المؤشرات/الطبقات، والعودة.
class _LandBar extends StatelessWidget {
  final AppState st;
  final VoidCallback onExit, onLayers, onInds;
  const _LandBar({
    required this.st,
    required this.onExit,
    required this.onLayers,
    required this.onInds,
  });
  @override
  Widget build(BuildContext context) {
    final c = st.candles;
    final px = c.isEmpty ? double.nan : c.last.close;
    Widget btn(IconData i, VoidCallback f, {bool gold = false}) => InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: f,
      child: Container(
        width: 30,
        height: 28,
        decoration: BoxDecoration(
          gradient: gold ? AppColors.goldGrad : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          i,
          size: 17,
          color: gold ? AppColors.onAccent : AppColors.text,
        ),
      ),
    );
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.card.withOpacity(0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 0.8),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            st.symbol.code,
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w900,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(width: 6),
          if (!px.isNaN)
            Text(
              st.symbol.fmt(px),
              style: const TextStyle(
                color: AppColors.gold,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          const SizedBox(width: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final t in AppState.timeframes.reversed)
                  InkWell(
                    borderRadius: BorderRadius.circular(7),
                    onTap: () => st.setTf(t),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: st.tf == t ? AppColors.goldGrad : null,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        t.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: st.tf == t
                              ? AppColors.onAccent
                              : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          btn(Icons.auto_graph_rounded, onInds),
          btn(Icons.layers_outlined, onLayers),
          btn(Icons.screen_lock_portrait_rounded, onExit, gold: true),
        ],
      ),
    );
  }
}

/// بطاقة Q الصغيرة (مبسّطة): حال السوق، أين سيكون السعر غالباً، وأي جهة أقرب.
class _QCard extends StatelessWidget {
  final AppState st;
  const _QCard({required this.st});
  @override
  Widget build(BuildContext context) {
    final q = st.qR!;
    final sym = st.symbol;
    final mood = const [
      'السوق هادئ — حركة صغيرة',
      'السوق عادي',
      'السوق متحرك — حركة كبيرة',
    ][q.regime];
    final col = q.regime == 2
        ? AppColors.down
        : (q.regime == 0 ? AppColors.up : AppColors.gold);
    final lean = q.leanUp
        ? ('أقرب للصعود', AppColors.up)
        : q.leanDown
        ? ('أقرب للهبوط', AppColors.down)
        : ('الاتجاه غير واضح', AppColors.muted);
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.card.withOpacity(0.93),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withOpacity(0.6), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Q',
                style: TextStyle(
                  color: AppColors.gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  mood,
                  style: TextStyle(
                    color: col,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          const Text(
            'السعر غالباً سيكون بين:',
            style: TextStyle(color: AppColors.muted, fontSize: 10.5),
          ),
          Text(
            '\u2066${sym.fmt(q.band(1, 12))}  —  ${sym.fmt(q.band(3, 12))}\u2069',
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            lean.$1,
            style: TextStyle(
              color: lean.$2,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (q.arrowStats.$2 > 0)
            Text(
              'أسهم Q على هذا الشارت: صحيحة ${q.arrowStats.$1} من ${q.arrowStats.$2} (${(q.arrowStats.$1 / q.arrowStats.$2 * 100).round()}%)',
              style: const TextStyle(color: AppColors.muted, fontSize: 10),
            ),
        ],
      ),
    );
  }
}
