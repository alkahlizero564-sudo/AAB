import 'dart:ui';
import '../models.dart';
import 'z_structure.dart';

/// نقطة حالة: خضراء = بدأت حالة صعود، حمراء = بدأت حالة هبوط.
class ZDot {
  final int index;
  final bool green;
  final double price; // الخضراء عند low الشمعة، الحمراء عند high الشمعة
  const ZDot(this.index, this.green, this.price);
}

/// تظهر دائرة واحدة عند انتقال حالة الهيكل وفق القمم والقيعان المؤكدة.
List<ZDot> zDots(List<Candle> c, {int k = 5}) {
  final states = zStructureStates(c, k: k);
  final out = <ZDot>[];
  var previous = 0;
  for (var i = 0; i < states.length; i++) {
    final current = states[i];
    if (current != 0 && current != previous) {
      out.add(ZDot(i, current == 1,
          current == 1 ? c[i].low : c[i].high));
    }
    if (current != 0) previous = current;
  }
  return out;
}

/// ارسم النقاط. xOf: رقم الشمعة إلى إحداثي x، yOf: السعر إلى إحداثي y.
void paintZDots(
  Canvas canvas,
  List<ZDot> dots,
  double Function(double index) xOf,
  double Function(double price) yOf, {
  double radius = 7,
  double gap = 14,
}) {
  final green = Paint()..color = const Color(0xFF2EBD59);
  final red = Paint()..color = const Color(0xFFE5483F);
  final ring = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  for (final d in dots) {
    final x = xOf(d.index.toDouble());
    final y = yOf(d.price) + (d.green ? gap : -gap);
    canvas.drawCircle(Offset(x, y), radius, d.green ? green : red);
    canvas.drawCircle(Offset(x, y), radius, ring);
  }
}
