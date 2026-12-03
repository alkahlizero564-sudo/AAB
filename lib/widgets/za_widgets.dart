import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../analysis/za_indicator.dart';
import '../models.dart';
import '../state/app_state.dart';

final ValueNotifier<(ZaResult, String)?> _zaState = ValueNotifier(null);
final Set<String> _zaBusyKeys = <String>{};

String _zaKey(AppState st, {
  required bool requireFib,
  required bool requireVolumeProfile,
  required bool requireStructure,
  required bool requireCandleConfirmation,
  required bool requireZDirection,
  required bool requireNearSwing,
}) {
  final c = st.candles;
  if (c.length < 2) {
    return '${st.symbol.code}|${st.tf}|empty|$requireFib|$requireVolumeProfile|$requireStructure|$requireCandleConfirmation|$requireZDirection|$requireNearSwing';
  }
  final closed = c[c.length - 2];
  return '${st.symbol.code}|${st.tf}|${c.length}|${closed.ts}|${closed.close}|$requireFib|$requireVolumeProfile|$requireStructure|$requireCandleConfirmation|$requireZDirection|$requireNearSwing';
}

/// يعيد علامات ZA المحسوبة للسوق والفريم والبيانات الحالية فقط.
List<ChartMark> zaChartMarks(AppState st, {
  bool requireFib = false,
  bool requireVolumeProfile = false,
  bool requireStructure = false,
  bool requireCandleConfirmation = false,
  bool requireZDirection = false,
  bool requireNearSwing = false,
}) {
  final key = _zaKey(st, requireFib: requireFib, requireVolumeProfile: requireVolumeProfile,
      requireStructure: requireStructure, requireCandleConfirmation: requireCandleConfirmation,
      requireZDirection: requireZDirection, requireNearSwing: requireNearSwing);
  final value = _zaState.value;
  if (value == null || value.$2 != key) return const [];
  return value.$1.marks;
}

/// نتيجة ZA الحالية، أو null إذا لم يكتمل الحساب بعد.
ZaResult? zaResultFor(AppState st, {
  bool requireFib = false,
  bool requireVolumeProfile = false,
  bool requireStructure = false,
  bool requireCandleConfirmation = false,
  bool requireZDirection = false,
  bool requireNearSwing = false,
}) {
  final key = _zaKey(st, requireFib: requireFib, requireVolumeProfile: requireVolumeProfile,
      requireStructure: requireStructure, requireCandleConfirmation: requireCandleConfirmation,
      requireZDirection: requireZDirection, requireNearSwing: requireNearSwing);
  final value = _zaState.value;
  if (value == null || value.$2 != key) return null;
  return value.$1;
}

/// حساب المؤشر في isolate حتى لا يوقف رسم الشارت أثناء معالجة المناطق.
/// يعيد true فقط عندما تتوفر نتيجة جديدة تستدعي إعادة رسم الواجهة.
Future<bool> ensureZa(AppState st, {
  bool requireFib = false,
  bool requireVolumeProfile = false,
  bool requireStructure = false,
  bool requireCandleConfirmation = false,
  bool requireZDirection = false,
  bool requireNearSwing = false,
}) async {
  final key = _zaKey(st, requireFib: requireFib, requireVolumeProfile: requireVolumeProfile,
      requireStructure: requireStructure, requireCandleConfirmation: requireCandleConfirmation,
      requireZDirection: requireZDirection, requireNearSwing: requireNearSwing);
  if (_zaBusyKeys.contains(key) || _zaState.value?.$2 == key) return false;
  if (st.candles.length < 2) return false;
  _zaBusyKeys.add(key);
  final data = List<Candle>.unmodifiable(st.candles);
  var changed = false;
  try {
    final result = await Isolate.run(() => analyzeZa(
          data,
          requireFib: requireFib,
          requireVolumeProfile: requireVolumeProfile,
          requireStructure: requireStructure,
          requireCandleConfirmation: requireCandleConfirmation,
          requireZDirection: requireZDirection,
          requireNearSwing: requireNearSwing,
        ));
    // لا نعرض نتيجة قديمة على رمز/فريم مختلف بعد تبديل المستخدم أثناء الحساب.
    if (_zaKey(st, requireFib: requireFib, requireVolumeProfile: requireVolumeProfile,
        requireStructure: requireStructure, requireCandleConfirmation: requireCandleConfirmation,
        requireZDirection: requireZDirection, requireNearSwing: requireNearSwing) == key) {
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
    if (_zaKey(st, requireFib: requireFib, requireVolumeProfile: requireVolumeProfile,
        requireStructure: requireStructure, requireCandleConfirmation: requireCandleConfirmation,
        requireZDirection: requireZDirection, requireNearSwing: requireNearSwing) == key) {
      _zaState.value = (fallback, key);
      changed = true;
    }
  } finally {
    _zaBusyKeys.remove(key);
  }
  return changed;
}
