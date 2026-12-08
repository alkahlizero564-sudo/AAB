# SMC Liquidity Order Block FVG Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use native execution of this plan task-by-task with verification after each slice.

**Goal:** بناء محرك مؤشر SMC مستقل يكتشف سحب السيولة ثم BOS ثم Order Block/FVG وإعادة الاختبار ويصدر إشارة BUY/SELL مع مستويات الصفقة.

**Architecture:** محرك تحليل Dart مستقل في `lib/analysis/` يعيد نتيجة قابلة للرسم، مع اختبار Python اصطناعي يثبت BUY وSELL وحالات الرفض. لا يتم ربط المؤشر بواجهة التطبيق في هذه المرحلة.

**Tech Stack:** Flutter/Dart الحالي، نماذج `Candle`، دالة `atr` الحالية، Python وMatplotlib/اختبارات بيانات اصطناعية.

**Spec:** `docs/specs/smc-liquidity-orderblock-fvg.md`

## Global Constraints
- لا إضافة إلى قائمة التطبيق قبل الموافقة على نتائج الاختبار.
- لا Commit أو Push إلى GitHub في هذه المرحلة.
- استخدام الشموع المكتملة فقط واستبعاد آخر شمعة.
- وقف الخسارة يُفحص قبل الهدف عند تعارض OHLC.
- صفقة واحدة نشطة ومنطقة واحدة الاستخدام.

## Review Focus
- منع استخدام Swing غير مؤكد أو بيانات مستقبلية.
- رفض BOS الذي يعتمد على ذيل بلا إغلاق.
- رفض FVG أصغر من 0.1 ATR.
- رفض الإشارة إذا لم تحدث عودة فعلية للمنطقة.
- ثبات حساب الدخول والوقف والأهداف للشراء والبيع.

### Task 1: نموذج ومواصفة المحرك
**Files:**
- Create: `lib/analysis/smc_indicator.dart`
- Reference: `lib/models.dart`, `lib/analysis/indicators.dart`

- [ ] تعريف `SmcZone`, `SmcSignal`, و`SmcResult` مع مستويات OB/FVG والسيولة وBOS.
- [ ] تنفيذ كشف القمم والقيعان المؤكدة وسحب السيولة وBOS.
- [ ] تنفيذ تحديد OB وFVG وإعادة الاختبار والتأكيد وإدارة الصفقة.
- [ ] Verify: فحص Dart syntax إن توفر Flutter؛ وإلا مراجعة بديلة عبر الاختبار Python ومقارنة الصيغ.

### Task 2: الاختبار الاصطناعي
**Files:**
- Create: `docs/test_smc_indicator.py`
- Create: `docs/smc-demand-buy.png`
- Create: `docs/smc-supply-sell.png`

- [ ] بناء بيانات BUY وSELL تحتوي التسلسل الكامل.
- [ ] اختبار أن الإشارة لا تظهر قبل BOS أو قبل العودة للمنطقة.
- [ ] اختبار أن شمعة التأكيد هي نقطة الدخول وأن المستويات صحيحة.
- [ ] Verify: تشغيل `python3 docs/test_smc_indicator.py` مع PASS صريح.

### Task 3: مراجعة النتائج
**Files:**
- Create: `docs/research/smc_indicator_review.md`

- [ ] توثيق القواعد، صور BUY/SELL، ونتائج الاختبار.
- [ ] عدم لمس `app_state.dart` أو `chart_screen.dart` أو `native_chart.dart` قبل موافقة مستقلة.
- [ ] Verify: مراجعة الملفات والتأكد من بقاء التغييرات محلية.
