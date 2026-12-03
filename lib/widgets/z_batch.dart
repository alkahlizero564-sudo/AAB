import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../analysis/z_indicator.dart';
import '../data/symbols.dart';
import '../models.dart';
import '../services/settings_service.dart';

// الرموز والإطارات حسب خطة الاختبار المسبقة
const _batchSymbols = ['XAU/USD', 'BTC/USD'];
const _batchTfs = ['30m', '1h', '4h'];
const _batchVariants = [-1, 11, 12];
const _variantNames = {-1: 'بلا إضافة', 11: '+ تباعد RSI', 12: '+ PDH/PDL'};

class _Cell {
  final String sym, tf;
  final int variant, nZ, wZ;
  final double eZ, eB;
  final String note;
  const _Cell(this.sym, this.tf, this.variant, this.nZ, this.wZ, this.eZ, this.eB, this.note);

  // معيار القبول: 60 صفقة على الأقل، وتوقع ≥ 0.10R، وتفوق على بلا فلتر ≥ 0.10R
  bool get pass => note.isEmpty && nZ >= 60 && eZ >= 0.10 && eZ - eB >= 0.10;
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
        try {
          final c = await widget.fetch(sym, tf);
          if (!mounted) return;
          if (c.length < 700) {
            setState(() => _cells.add(_Cell(sym.code, tf, -1, 0, 0, 0, 0, 'بيانات قليلة: ${c.length} شمعة')));
            continue;
          }
          for (final v in _batchVariants) {
            final r = await runZ(c, s: widget.settings, sym: sym, extra: v);
            if (!mounted) return;
            final st = r.stats;
            setState(() => _cells.add(_Cell(
                  sym.code,
                  tf,
                  v,
                  (st['nZ'] ?? 0).toInt(),
                  (st['wZ'] ?? 0).toInt(),
                  st['eZ'] ?? 0,
                  st['eB'] ?? 0,
                  '',
                )));
          }
        } catch (e) {
          if (!mounted) return;
          setState(() => _cells.add(_Cell(sym.code, tf, -1, 0, 0, 0, 0, 'خطأ: $e')));
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = 'انتهى';
    });
  }

  String _verdict(int v) {
    final list = _cells.where((c) => c.variant == v).toList();
    if (list.isEmpty) return '-';
    final p = list.where((c) => c.pass).length;
    return '$p من ${list.length} حالات ناجحة — ${p >= 4 ? "نجح" : "فشل"}';
  }

  void _copy() {
    final b = StringBuffer();
    for (final c in _cells) {
      if (c.note.isNotEmpty) {
        b.writeln('${c.sym} ${c.tf}: ${c.note}');
      } else {
        b.writeln(
            '${c.sym} ${c.tf} ${_variantNames[c.variant]}: Z ${c.nZ} صفقة، نجاح ${c.wZ}/${c.nZ}، '
            'توقع ${c.eZ.toStringAsFixed(2)}R، بلا فلتر ${c.eB.toStringAsFixed(2)}R ${c.pass ? "✔" : "✘"}');
      }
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
            const SizedBox(height: 8),
            Text(_status),
            for (final v in _batchVariants)
              if (_cells.any((c) => c.variant == v))
                Text('${_variantNames[v]}: ${_verdict(v)}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final c in _cells)
              Text(c.note.isNotEmpty
                  ? '${c.sym} ${c.tf}: ${c.note}'
                  : '${c.sym} ${c.tf} ${_variantNames[c.variant]}: Z ${c.nZ} صفقة، '
                      'نجاح ${c.nZ == 0 ? 0 : (c.wZ * 100 / c.nZ).round()}%، '
                      'توقع ${c.eZ.toStringAsFixed(2)}R (بلا فلتر ${c.eB.toStringAsFixed(2)}R) '
                      '${c.pass ? "✔" : "✘"}'),
          ],
        ),
      ),
    );
  }
}
