import 'dart:ui';
import '../models.dart';

/// نقطة حالة: خضراء = بدأت حالة صعود، حمراء = بدأت حالة هبوط.
class ZDot {
  final int index;
  final bool green;
  final double price; // الخضراء عند low الشمعة، الحمراء عند high الشمعة
  const ZDot(this.index, this.green, this.price);
}

/// القاعدة: قمة وقاع مؤكدان بعد k شموع.
/// صعود = القمة الأخيرة أعلى من السابقة والقاع الأخير أعلى من السابق.
/// هبوط = العكس. تظهر النقطة مرة واحدة عند تغير الحالة، ولا تُعاد رسمها.
List<ZDot> zDots(List<Candle> c, {int k = 5}) {
  final n = c.length;
  final out = <ZDot>[];
  if (n < 2 * k + 10) return out;

  final hiConf = <int>[];
  final hiVal = <double>[];
  final loConf = <int>[];
  final loVal = <double>[];
  for (var i = k; i < n - k; i++) {
    var isH = true, isL = true;
    for (var j = i - k; j <= i + k; j++) {
      if (c[j].high > c[i].high) isH = false;
      if (c[j].low < c[i].low) isL = false;
    }
    if (isH) {
      hiConf.add(i + k);
      hiVal.add(c[i].high);
    }
    if (isL) {
      loConf.add(i + k);
      loVal.add(c[i].low);
    }
  }

  var ih = 0, il = 0, state = 0;
  final hh = <double>[];
  final ll = <double>[];
  for (var i = 0; i < n; i++) {
    while (ih < hiConf.length && hiConf[ih] <= i) {
      hh.add(hiVal[ih]);
      ih++;
    }
    while (il < loConf.length && loConf[il] <= i) {
      ll.add(loVal[il]);
      il++;
    }
    if (hh.length < 2 || ll.length < 2) continue;
    var s = state;
    if (hh.last > hh[hh.length - 2] && ll.last > ll[ll.length - 2]) s = 1;
    if (hh.last < hh[hh.length - 2] && ll.last < ll[ll.length - 2]) s = -1;
    if (s != state) {
      state = s;
      out.add(ZDot(i, s == 1, s == 1 ? c[i].low : c[i].high));
    }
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
