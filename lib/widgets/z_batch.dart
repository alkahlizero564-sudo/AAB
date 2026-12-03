import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../analysis/z_walk.dart';
import '../data/symbols.dart';
import '../models.dart';
import '../services/settings_service.dart';

// الرموز والإطارات حسب خطة الاختبار
const _batchSymbols = ['XAU/USD', 'BTC/USD'];
const _batchTfs = ['30m', '1h', '4h'];

class _Cell {
  final String sym, tf;
  final ZWalkResult? r;
  final String note;
  const _Cell(this.sym, this.tf, this.r, this.note);
}

class ZBatchButton extends StatefulWidget {
  const ZBatchButton({super.key, required this.settings, required this.fetch});
  final AppSettings settings;
  final Future<List<Candle>> Function(MarketSymbol s, String tf) fetch;

  @override
  State<ZBatchButton> createState() => _ZBatchButtonState();
}

class _ZBatchButtonState extends State<ZBatchButton> {
  bool _busy = false;
  String _status = '';
  final List<_Cell> _cells = [];
  String _exSym = 'XAU/USD';
  String _exTf = '30m';

  Future<void> _run() async {
    final syms = [for (final s in allSymbols) if (_batchSymbols.contains(s.code)) s];
    if (syms.isEmpty) {
      setState(() => _status =
          'لم أجد ${_batchSymbols.join(' و ')} بين الرموز. تحقق من أكواد الرموز في symbols.dart');
      return;
    }
    setState(() {
      _busy = true;
      _cells.clear();
      _status = 'جاري الاختبار…';
    });
    for (final sym in syms) {
      for (final tf in _batchTfs) {
        if (!mounted) return;
        setState(() => _status = 'جاري: ${sym.code} $tf');
        await Future.delayed(Duration.zero); // نترك الواجهة تتحدث قبل الحساب
        try {
          final c = await widget.fetch(sym, tf);
          if (!mounted) return;
          if (c.length < 700) {
            setState(() => _cells.add(_Cell(sym.code, tf, null, 'بيانات قليلة: ${c.length} شمعة')));
            continue;
          }
          final r = zWalk(c, widget.settings, sym);
          if (!mounted) return;
          setState(() => _cells.add(_Cell(sym.code, tf, r, '')));
        } catch (e) {
          if (!mounted) return;
          setState(() => _cells.add(_Cell(sym.code, tf, null, 'خطأ: $e')));
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = 'انتهى';
    });
  }

  /// يصدّر الشموع بصيغة CSV إلى الحافظة، من نفس المصدر الذي يقرأه Z.
  Future<void> _exportCsv() async {
    final sym = allSymbols.firstWhere((s) => s.code == _exSym, orElse: () => allSymbols.first);
    setState(() => _status = 'جاري جلب شموع ${sym.code} $_exTf…');
    try {
      final c = await widget.fetch(sym, _exTf);
      final b = StringBuffer('datetime;open;high;low;close\n');
      for (final k in c) {
        b.writeln('${k.time.toUtc().toIso8601String()};${k.open};${k.high};${k.low};${k.close}');
      }
      await Clipboard.setData(ClipboardData(text: b.toString()));
      if (!mounted) return;
      setState(() => _status = 'نُسخت ${c.length} شمعة من ${sym.code} $_exTf');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'فشل التصدير: $e');
    }
  }

  String _line(_Cell c) {
    if (c.r == null) return '${c.sym} ${c.tf}: ${c.note}';
    final r = c.r!;
    final pct = r.nZ == 0 ? 0 : (r.wZ * 100 / r.nZ).round();
    final share = (r.maxShare * 100).round();
    return '${c.sym} ${c.tf}: ${r.nZ} صفقة، نجاح $pct%، '
        'Z ${r.eZ.toStringAsFixed(2)}R، بلا فلتر ${r.eB.toStringAsFixed(2)}R، '
        'فترات موجبة ${r.posBlocks}/5، أكبر حصة ربح $share% '
        '${r.pass ? "✔" : "✘"}';
  }

  String _verdict() {
    final done = _cells.where((c) => c.r != null).toList();
    if (done.isEmpty) return '-';
    final p = done.where((c) => c.r!.pass).length;
    return '$p من ${_cells.length} حالات ناجحة — ${p >= 4 ? "نجح الإصدار 2" : "فشل الإصدار 2"}';
  }

  void _copy() {
    final b = StringBuffer()..writeln(_verdict());
    for (final c in _cells) {
      b.writeln(_line(c));
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نُسخت النتائج')));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              FilledButton(
                onPressed: _busy ? null : _run,
                child: const Text('اختبار دفعي'),
              ),
              const SizedBox(width: 8),
              if (_cells.isNotEmpty)
                OutlinedButton(onPressed: _copy, child: const Text('نسخ')),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              DropdownButton<String>(
                value: _exSym,
                items: [for (final s in _batchSymbols) DropdownMenuItem(value: s, child: Text(s))],
                onChanged: (v) => setState(() => _exSym = v ?? _exSym),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _exTf,
                items: [for (final t in _batchTfs) DropdownMenuItem(value: t, child: Text(t))],
                onChanged: (v) => setState(() => _exTf = v ?? _exTf),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _busy ? null : _exportCsv,
                child: const Text('نسخ الشموع CSV'),
              ),
            ]),
            const SizedBox(height: 8),
            Text(_status),
            if (_cells.isNotEmpty)
              Text(_verdict(), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final c in _cells) Text(_line(c)),
          ],
        ),
      ),
    );
  }
}
