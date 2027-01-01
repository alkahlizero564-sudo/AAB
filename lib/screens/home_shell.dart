import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'backtest_screen.dart';
import 'chart_screen.dart';
import 'dashboard_screen.dart';
import 'markets_screen.dart';
import 'news_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const _titles = ['التوصيات', 'الشارت', 'الأسواق', 'الأخبار', 'الإعدادات'];
  static const _icons = [
    Icons.insights_outlined,
    Icons.candlestick_chart_outlined,
    Icons.public_outlined,
    Icons.article_outlined,
    Icons.tune_outlined,
  ];
  static const _iconsOn = [
    Icons.insights,
    Icons.candlestick_chart,
    Icons.public,
    Icons.article,
    Icons.tune,
  ];

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final onChart = st.tab == 1;
    final land = MediaQuery.orientationOf(context) == Orientation.landscape;
    return Scaffold(
      // صفحة الشارت لها رأسها الخاص (الرمز والأدوات): نخفي الشريط العلوي لنكسب مساحة
      appBar: onChart
          ? null
          : AppBar(
              backgroundColor: AppColors.surface,
              centerTitle: false,
              titleSpacing: 4,
              title: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: AppColors.goldGrad,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Text('A',
                      style: TextStyle(
                          color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 17, height: 1.1)),
                ),
                const SizedBox(width: 10),
                Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_titles[st.tab],
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                              color: AppColors.text,
                              height: 1.15)),
                      const Text('AAB PRO',
                          style: TextStyle(
                              fontSize: 9.5,
                              letterSpacing: 2,
                              color: AppColors.gold,
                              fontWeight: FontWeight.w700,
                              height: 1.1)),
                    ]),
              ]),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(height: 0.8, color: AppColors.border),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 10),
                  child: Material(
                    color: AppColors.card,
                    shape: const CircleBorder(side: BorderSide(color: AppColors.border, width: 0.8)),
                    child: IconButton(
                      tooltip: 'تحديث',
                      visualDensity: VisualDensity.compact,
                      icon: st.loading
                          ? const SizedBox(
                              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded, size: 20, color: AppColors.gold),
                      onPressed: st.refresh,
                    ),
                  ),
                ),
              ],
            ),
      drawer: Drawer(
        backgroundColor: AppColors.surface,
        child: SafeArea(
          child: Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF17233B), AppColors.surface],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.candlestick_chart, size: 40, color: AppColors.gold),
                SizedBox(height: 10),
                Text('AAB', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                Text('توصيات فوركس • ذهب • أسهم • كريبتو',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            for (var i = 0; i < _titles.length; i++)
              ListTile(
                leading: Icon(st.tab == i ? _iconsOn[i] : _icons[i],
                    color: st.tab == i ? AppColors.accent : AppColors.muted),
                title: Text(_titles[i]),
                selected: st.tab == i,
                onTap: () {
                  st.setTab(i);
                  Navigator.of(context).pop();
                },
              ),
            ListTile(
              leading: const Icon(Icons.science, color: AppColors.muted),
              title: const Text('اختبار المحرك (Backtest)'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BacktestScreen()));
              },
            ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'التحليل الفني احتمالي ولا يضمن الربح — ليس نصيحة مالية.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ),
          ]),
        ),
      ),
      body: SafeArea(
        top: onChart,
        bottom: false,
        child: _TabFade(
          tab: st.tab,
          child: IndexedStack(
          index: st.tab,
          children: const [
            DashboardScreen(),
            ChartScreen(),
            MarketsScreen(),
            NewsScreen(),
            SettingsScreen(),
          ],
        ),
        ),
      ),
      bottomNavigationBar: onChart && (st.chartFull || land)
          ? null
          : SafeArea(
              top: false,
              child: Container(
                height: 66,
                margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.border, width: 0.8),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 6))],
                ),
                child: Row(children: [
                  for (final i in const [0, 2, 1, 3, 4])
                    Expanded(
                      child: i == 1
                          // زر الشارت في المنتصف: دائرة ذهبية بارزة
                          ? Center(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  st.setTab(1);
                                },
                                child: Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    gradient: AppColors.goldGrad,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: st.tab == 1 ? AppColors.text : Colors.transparent, width: 1.5),
                                    boxShadow: [
                                      BoxShadow(color: AppColors.accent.withOpacity(0.45), blurRadius: 14),
                                    ],
                                  ),
                                  child: const Icon(Icons.candlestick_chart,
                                      color: AppColors.onAccent, size: 26),
                                ),
                              ),
                            )
                          : InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                st.setTab(i);
                              },
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                                  decoration: BoxDecoration(
                                    color:
                                        st.tab == i ? AppColors.accent.withOpacity(0.16) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(st.tab == i ? _iconsOn[i] : _icons[i],
                                      size: 22, color: st.tab == i ? AppColors.gold : AppColors.muted),
                                ),
                                const SizedBox(height: 2),
                                Text(_titles[i],
                                    style: TextStyle(
                                        fontSize: 10,
                                        height: 1.1,
                                        fontWeight: st.tab == i ? FontWeight.w700 : FontWeight.w500,
                                        color: st.tab == i ? AppColors.gold : AppColors.muted)),
                              ]),
                            ),
                    ),
                ]),
              ),
            ),
    );
  }
}


/// انتقال ناعم عند تغيير التبويب (تلاشٍ وانزلاق خفيف) مع الإبقاء على حالة كل شاشة.
class _TabFade extends StatefulWidget {
  final int tab;
  final Widget child;
  const _TabFade({required this.tab, required this.child});
  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(_TabFade old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, child) => Opacity(
          opacity: 0.35 + 0.65 * _a.value,
          child: Transform.translate(offset: Offset(0, 14 * (1 - _a.value)), child: child),
        ),
      );
}
