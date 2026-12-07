import 'package:flutter_test/flutter_test.dart';
import 'package:aab/widgets/native_chart.dart';

void main() {
  test('POC layer selection persists and copies independently', () {
    final enabled = ChartLayers()..poc = true;
    expect(enabled.toJson()['poc'], isTrue);

    final restored = ChartLayers()..fromJson(enabled.toJson());
    expect(restored.poc, isTrue);
    expect(restored.vp, isFalse);

    expect(restored.copyWith().poc, isTrue);
    final disabledCopy = restored.copyWith(poc: false);
    expect(disabledCopy.poc, isFalse);
    expect(restored.poc, isTrue);
  });

  test('filtered fast MACD selection persists', () {
    final selected = ChartLayers()..sub = 'macd_fast';
    final restored = ChartLayers()..fromJson(selected.toJson());
    expect(restored.sub, 'macd_fast');
  });
}
