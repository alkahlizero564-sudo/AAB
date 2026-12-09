import 'package:flutter_test/flutter_test.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  test('PO and standalone POC persist and copy independently', () {
    final enabled = ChartLayers()
      ..poc = true
      ..po = true;
    expect(enabled.toJson()['poc'], isTrue);
    expect(enabled.toJson()['po'], isTrue);

    final restored = ChartLayers()..fromJson(enabled.toJson());
    expect(restored.poc, isTrue);
    expect(restored.po, isTrue);
    expect(restored.vp, isFalse);

    expect(restored.copyWith().poc, isTrue);
    expect(restored.copyWith().po, isTrue);
    final disabledCopy = restored.copyWith(poc: false);
    expect(disabledCopy.poc, isFalse);
    expect(disabledCopy.po, isTrue);
    final movingDisabled = restored.copyWith(po: false);
    expect(movingDisabled.po, isFalse);
    expect(movingDisabled.poc, isTrue);
    expect(restored.poc, isTrue);
    expect(restored.po, isTrue);
  });

  test('TP selection persists and can be toggled independently', () {
    final enabled = ChartLayers()..tp = true;
    expect(enabled.toJson()['tp'], isTrue);

    final restored = ChartLayers()..fromJson(enabled.toJson());
    expect(restored.tp, isTrue);
    expect(restored.copyWith().tp, isTrue);
    expect(restored.copyWith(tp: false).tp, isFalse);
    expect(restored.tp, isTrue);
  });

  test('filtered fast MACD selection persists', () {
    final selected = ChartLayers()..sub = 'macd_fast';
    final restored = ChartLayers()..fromJson(selected.toJson());
    expect(restored.sub, 'macd_fast');
  });

  test('AN0 layer selection persists and copies independently', () {
    final selected = ChartLayers()..an0 = true;
    final restored = ChartLayers()..fromJson(selected.toJson());
    expect(restored.an0, isTrue);
    expect(restored.copyWith().an0, isTrue);
    expect(restored.copyWith(an0: false).an0, isFalse);
    expect(restored.an0, isTrue);
  });
}
