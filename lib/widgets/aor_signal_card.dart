import 'package:flutter/material.dart';

import '../analysis/aor_indicator.dart';
import '../models.dart';
import '../theme.dart';
import 'common.dart';

class AorSignalCard extends StatelessWidget {
  final List<Candle> candles;
  final MarketSymbol symbol;
  final String timeframe;

  const AorSignalCard({
    super.key,
    required this.candles,
    required this.symbol,
    required this.timeframe,
  });

  @override
  Widget build(BuildContext context) {
    const bosLookback = 20;
    const minTrendCandles = 220;
    final enoughData = candles.length >= minTrendCandles;
    final signals = enoughData ? aorSignals(candles) : const <AorSignal>[];
    final latest = signals.isEmpty ? null : signals.last;
    final isFresh = latest != null && candles.length - 1 - latest.index <= 2;
    final direction = latest?.isBuy == true ? Direction.buy : Direction.sell;
    final color = latest == null ? AppColors.accent : dirColor(direction);

    String biasLabel(int bias) => bias > 0
        ? 'صاعد'
        : bias < 0
            ? 'هابط'
            : 'محايد/غير واضح';

    return Panel(
      title: 'AOR | مؤشر الأوردر بلوك',
      icon: Icons.candlestick_chart_outlined,
      trailing: const Tag('مستقل', color: AppColors.accent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (latest == null) ...[
            Row(
              children: [
                Icon(
                  enoughData
                      ? Icons.hourglass_empty_rounded
                      : Icons.downloading_rounded,
                  size: 19,
                  color: AppColors.gold,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    enoughData
                        ? 'لا توجد إشارة شراء أو بيع مؤكدة الآن'
                        : 'AOR ينتظر تحميل 220 شمعة لتأكيد الترند',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withOpacity(0.45)),
                  ),
                  child: Icon(
                    latest.isBuy
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    color: color,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${latest.isBuy ? 'شراء BUY' : 'بيع SELL'} • ${symbol.code}',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isFresh
                            ? 'إعادة اختبار ورفض مؤكّدان • $timeframe'
                            : 'آخر إشارة منذ ${candles.length - 1 - latest.index} شمعة — ليست دخولًا حديثًا',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Tag(isFresh ? 'حديثة' : 'سابقة', color: color),
              ],
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                _Value(label: 'الدخول', value: symbol.fmt(latest.entry)),
                _Value(
                    label: 'وقف الخسارة', value: symbol.fmt(latest.stopLoss)),
                _Value(
                    label: 'الهدف (2R)', value: symbol.fmt(latest.takeProfit)),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              'منطقة الأوردر بلوك: ${symbol.fmt(latest.zoneBottom)} — ${symbol.fmt(latest.zoneTop)}',
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
            const SizedBox(height: 6),
            Text(
              'الترند العام: ${biasLabel(latest.overallTrend)} • '
              'هيكل السوق: ${biasLabel(latest.marketStructure)}',
              style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'الهيكل الداخلي: ${biasLabel(latest.internalStructure)} • '
              'CHoCH: ${latest.choch == 0 ? 'غير موجود' : biasLabel(latest.choch)}',
              style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'الفريم الأعلى: ${biasLabel(latest.higherTimeframeBias)} • '
              '${latest.premiumDiscount < 0 ? 'Discount' : latest.premiumDiscount > 0 ? 'Premium' : 'Equilibrium'} • '
              'Equal Liquidity: ${latest.equalLiquidity ? 'نعم' : 'لا'}',
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'القواعد الثابتة: Equal High/Low liquidity sweep + هيكل داخلي ورئيسي + '
            'CHoCH/BOS + فريم أعلى + Premium/Discount + اندفاع قوي + FVG وOB مُفلتران '
            '+ أول إعادة اختبار مع شمعة رفض. '
            'إشارات AOR مستقلة ولا تغيّر توصية المحرك العام.',
            style: TextStyle(
              color: AppColors.muted.withOpacity(0.9),
              fontSize: 10.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _Value extends StatelessWidget {
  final String label;
  final String value;

  const _Value({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsetsDirectional.only(end: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border.withOpacity(0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(color: AppColors.muted, fontSize: 10)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
