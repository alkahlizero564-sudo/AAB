import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'premarket_view.dart';

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});
  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  int tab = 0; // 0 = news, 1 = pre-market analysis

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('الأخبار'), icon: Icon(Icons.newspaper, size: 18)),
              ButtonSegment(
                  value: 1,
                  label: Text('تحليل قبل الافتتاح'),
                  icon: Icon(Icons.wb_twilight, size: 18)),
            ],
            selected: {tab},
            onSelectionChanged: (v) => setState(() => tab = v.first),
          ),
        ),
      ),
      Expanded(
        child: tab == 0 ? const _NewsList() : const PreMarketView(),
      ),
    ]);
  }
}

class _NewsList extends StatefulWidget {
  const _NewsList();

  @override
  State<_NewsList> createState() => _NewsListState();
}

class _NewsListState extends State<_NewsList> {
  int _filter = 0;
  static const _labels = ['الكل', 'الذهب', 'عملات', 'كريبتو', 'مؤشرات'];
  static const _keys = <List<String>>[
    [],
    ['gold', 'xau', 'ذهب', 'silver', 'metal'],
    ['usd', 'eur', 'gbp', 'jpy', 'fed', 'dollar', 'forex', 'دولار', 'يورو', 'فائدة'],
    ['btc', 'eth', 'crypto', 'bitcoin', 'بيتكوين', 'كريبتو'],
    ['nasdaq', 'sp500', 'dow', 'stock', 'index', 'مؤشر', 'أسهم'],
  ];

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'الآن';
    if (d.inMinutes < 60) return 'منذ ${d.inMinutes} دقيقة';
    if (d.inHours < 24) return 'منذ ${d.inHours} ساعة';
    return 'منذ ${d.inDays} يوم';
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final keys = _keys[_filter];
    final items = keys.isEmpty
        ? st.news
        : st.news.where((n) {
            final txt = '${n.title} ${n.summary} ${n.source}'.toLowerCase();
            return keys.any(txt.contains);
          }).toList();

    return RefreshIndicator(
      onRefresh: st.loadNews,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Row(children: [
            const Icon(Icons.circle, size: 8, color: Color(0xFF34D399)),
            const SizedBox(width: 6),
            const Text('أخبار السوق لحظة بلحظة',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const Spacer(),
            if (st.newsLoading)
              const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _labels.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final on = _filter == i;
                return GestureDetector(
                  onTap: () => setState(() => _filter = i),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: on ? AppColors.accent : AppColors.card,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: on ? AppColors.accent : AppColors.border,
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      _labels[i],
                      style: TextStyle(
                        color: on ? Colors.white : AppColors.muted,
                        fontSize: 11,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          if (st.newsError != null && st.news.isEmpty) ErrorBanner(st.newsError!),
          if (items.isEmpty && !st.newsLoading)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: const Text('لا توجد أخبار ضمن هذا التصنيف حالياً',
                  style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
          for (final n in items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border, width: 0.8),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => launchUrl(Uri.parse(n.url),
                      mode: LaunchMode.externalApplication),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              n.source,
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _ago(n.time),
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        Text(
                          n.title,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            height: 1.38,
                          ),
                        ),
                        if (n.summary.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            n.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11.5,
                              height: 1.38,
                            ),
                          ),
                        ],
                        const SizedBox(height: 7),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              'اقرأ الخبر',
                              style: TextStyle(
                                color: AppColors.gold,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(width: 3),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 12,
                              color: AppColors.gold,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
