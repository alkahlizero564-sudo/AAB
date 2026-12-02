import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../analysis/z_indicator.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// آخر نتيجة لـ Z مع المفتاح (الرمز|الفريم) الذي حُسبت له.
final ValueNotifier<(ZResult, String)?> _zState = ValueNotifier(null);
bool _zBusy = false;

/// علامات Z للرسم على الشارت، تظهر فقط لنفس الرمز والفريم الذي حُسبت له
List<ChartMark> zChartMarks(AppState st) {
  final key = '${st.symbol.code}|${st.tf}';
  final v = _zState.value;
  if (v == null || v.$2 != key || v.$1.lean == 0) return const [];
  return v.$1.marks;
}

/// نتيجة Z لنفس الرمز والفريم الحاليين (null إن لم تُحسب بعد)
ZResult? zResultFor(AppState st) {
  final key = '${st.symbol.code}|${st.tf}';
  final v = _zState.value;
  if (v == null || v.$2 != key) return null;
  return v.$1;
}

String _zTried = '';

/// يحسب Z في الخلفية (بدون نافذة) عندما يكون مؤشر Z مشغّلاً ولا توجد نتيجة لهذا الرمز والفريم
Future<void> ensureZ(AppState st) async {
  final key = '${st.symbol.code}|${st.tf}';
  if (_zBusy || _zTried == key || _zState.value?.$2 == key) return;
  _zBusy = true;
  _zTried = key;
  try {
    var c = st.candles;
    try {
      final h = await st.fetchLong();
      if (h.length > c.length) c = h;
    } catch (_) {}
    final r = await runZ(c, s: st.settings, sym: st.symbol);
    _zState.value = (r, key);
  } catch (_) {
    // نتجاهل الخطأ: المؤشر يبقى بلا نتيجة حتى يُغيَّر الرمز أو الفريم
  } finally {
    _zBusy = false;
  }
}

Future<void> _runZ(BuildContext context, AppState st) async {
  if (_zBusy) return;
  HapticFeedback.mediumImpact();
  _zBusy = true;
  final key = '${st.symbol.code}|${st.tf}';
  final prog = ValueNotifier<double>(0);
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog(
    context: nav.context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Z يحلّل الشارت…',
          style: TextStyle(color: AppColors.text, fontSize: 15)),
      content: ValueListenableBuilder<double>(
        valueListenable: prog,
        builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          LinearProgressIndicator(value: v == 0 ? null : v),
          const SizedBox(height: 10),
          Text('${(v * 100).toStringAsFixed(0)}%',
              style: const TextStyle(color: AppColors.muted)),
        ]),
      ),
    ),
  );
  ZResult r;
  try {
    var c = st.candles;
    try {
      final h = await st.fetchLong();
      if (h.length > c.length) c = h;
    } catch (_) {}
    r = await runZ(c,
        s: st.settings, sym: st.symbol, onProgress: (p) => prog.value = p);
  } catch (e) {
    r = ZResult(false, 0, 0, 0, 0, const [], 'تعذر التحليل: $e');
  }
  _zBusy = false;
  nav.pop();
  _zState.value = (r, key);
  showModalBottomSheet(
    context: nav.context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Z — مختبَر على بيانات الشارت',
                  style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(r.report,
                  style: const TextStyle(
                      color: AppColors.text, fontSize: 12.5, height: 1.5)),
            ]),
      ),
    ),
  );
}

/// زر Z في الشريط العلوي.
class ZButton extends StatelessWidget {
  const ZButton({super.key});
  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final key = '${st.symbol.code}|${st.tf}';
    return ValueListenableBuilder<(ZResult, String)?>(
      valueListenable: _zState,
      builder: (_, v, __) {
        final on = v != null && v.$2 == key && v.$1.signal != 0;
        return Tooltip(
          message: 'Z',
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _runZ(context, context.read<AppState>()),
            child: Container(
              width: 25,
              height: 28,
              margin: const EdgeInsets.symmetric(horizontal: 0.25),
              decoration: BoxDecoration(
                color: on ? AppColors.gold.withOpacity(0.18) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.bolt_rounded,
                  size: 17,
                  color: on ? AppColors.gold : AppColors.text.withOpacity(0.85)),
            ),
          ),
        );
      },
    );
  }
}

/// شريط اتجاه Z أسفل الشارت: شراء/بيع دائماً مع شارة الجودة والدخول والوقف وTP1 وTP2.
class ZBar extends StatelessWidget {
  const ZBar({super.key});
  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final key = '${st.symbol.code}|${st.tf}';
    final MarketSymbol sym = st.symbol;
    return ValueListenableBuilder<(ZResult, String)?>(
      valueListenable: _zState,
      builder: (_, v, __) {
        if (v == null || v.$2 != key || v.$1.lean == 0) {
          return const SizedBox.shrink();
        }
        final z = v.$1;
        final base = z.lean > 0 ? AppColors.up : AppColors.down;
        final qTxt = z.quality == 2
            ? 'موثوقة'
            : z.quality == 1
                ? 'متوسطة'
                : 'ضعيفة';
        final qCol = z.quality == 2
            ? AppColors.up
            : z.quality == 1
                ? AppColors.gold
                : AppColors.muted;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(
                top: BorderSide(
                    color: base.withOpacity(z.quality == 0 ? 0.3 : 0.7))),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                  color: z.quality == 0 ? base.withOpacity(0.45) : base,
                  borderRadius: BorderRadius.circular(7)),
              child: Text('Z ${z.lean > 0 ? 'شراء' : 'بيع'}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12)),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: qCol.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6)),
              child: Text(qTxt,
                  style: TextStyle(
                      color: qCol, fontSize: 10.5, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  'دخول ${sym.fmt(z.entry)} • وقف ${sym.fmt(z.sl)} • TP1 ${sym.fmt(z.tp1)} • TP2 ${sym.fmt(z.tp)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.text, fontSize: 10.5)),
            ),
          ]),
        );
      },
    );
  }
}
