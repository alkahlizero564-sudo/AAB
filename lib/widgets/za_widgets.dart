import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../analysis/za_indicator.dart';
import '../models.dart';
import '../state/app_state.dart';

final ValueNotifier<(ZaResult, String)?> _zaState = ValueNotifier(null);
bool _zaBusy = false;

String _zaKey(AppState st) {
  final c = st.candles;
  if (c.length < 2) return '${st.symbol.code}|${st.tf}|empty';
  final closed = c[c.length - 2];
  return '${st.symbol.code}|${st.tf}|${c.length}|${closed.ts}|${closed.close}';
}

/// يعيد علامات ZA المحسوبة للسوق والفريم والبيانات الحالية فقط.
List<ChartMark> zaChartMarks(AppState st) {
  final key = _zaKey(st);
  final value = _zaState.value;
  if (value == null || value.$2 != key) return const [];
  return value.$1.marks;
}

/// نتيجة ZA الحالية، أو null إذا لم يكتمل الحساب بعد.
ZaResult? zaResultFor(AppState st) {
  final key = _zaKey(st);
  final value = _zaState.value;
  if (value == null || value.$2 != key) return null;
  return value.$1;
}

/// حساب المؤشر في isolate حتى لا يوقف رسم الشارت أثناء معالجة المناطق.
/// يعيد true فقط عندما تتوفر نتيجة جديدة تستدعي إعادة رسم الواجهة.
Future<bool> ensureZa(AppState st) async {
  final key = _zaKey(st);
  if (_zaBusy || _zaState.value?.$2 == key) return false;
  if (st.candles.length < 2) return false;
  _zaBusy = true;
  final data = List<Candle>.unmodifiable(st.candles);
  var changed = false;
  try {
    final result = await Isolate.run(() => analyzeZa(data));
    // لا نعرض نتيجة قديمة على رمز/فريم مختلف بعد تبديل المستخدم أثناء الحساب.
    if (_zaKey(st) == key) {
      _zaState.value = (result, key);
      changed = true;
    }
  } catch (e) {
    final fallback = ZaResult(
      marks: const [],
      signal: 0,
      buyCount: 0,
      sellCount: 0,
      latestBias: 0,
      latestTs: 0,
      status: 'تعذر حساب ZA: $e',
    );
    if (_zaKey(st) == key) {
      _zaState.value = (fallback, key);
      changed = true;
    }
  } finally {
    _zaBusy = false;
  }
  return changed;
}
