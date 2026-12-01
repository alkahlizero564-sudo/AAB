import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'analysis/ob_pro.dart';
import 'models.dart';
import 'screens/home_shell.dart';
import 'state/app_state.dart';
import 'state/premarket_state.dart';
import 'theme.dart';
import 'services/alert_service.dart';

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AlertService.boot();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()..init()),
        ChangeNotifierProvider(create: (_) => PreMarketState()),
      ],
      child: const App(),
    ),
  );
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AAB',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      theme: buildTheme(),
      scrollBehavior: const _SmoothScroll(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          children: [
            child!,
            const Positioned(left: 12, bottom: 90, child: _ObTestButton()),
          ],
        ),
      ),
      home: const HomeShell(),
    );
  }
}

/// زر اختبار مؤقت لمؤشر OB Pro (يُحذف بعد الانتهاء من الاختبار).
class _ObTestButton extends StatelessWidget {
  const _ObTestButton();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.amber,
      elevation: 4,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          final ctx = navKey.currentContext;
          if (ctx == null) return;
          final st = ctx.read<AppState>();
          showDialog(context: ctx, builder: (_) => _ObDialog(st));
        },
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: Icon(Icons.science, color: Colors.black),
        ),
      ),
    );
  }
}

class _ObDialog extends StatefulWidget {
  final AppState st;
  const _ObDialog(this.st);

  @override
  State<_ObDialog> createState() => _ObDialogState();
}

class _ObDialogState extends State<_ObDialog> {
  late final Future<List<Candle>> _data;

  @override
  void initState() {
    super.initState();
    _data = widget.st.fetchLong(count: 3000).catchError((_) => widget.st.candles);
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    return AlertDialog(
      title: const Text('اختبار OB Pro'),
      content: FutureBuilder<List<Candle>>(
        future: _data,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox(
                height: 60, child: Center(child: CircularProgressIndicator()));
          }
          final c = snap.data ?? const <Candle>[];
          if (c.length < 100) {
            return const Text('الشموع قليلة. افتح الشارت وانتظر التحميل ثم أعد المحاولة.');
          }
          final r = obProQuickTest(c);
          final pct = (r.winRate * 100).toStringAsFixed(1);
          return Text(
            'السوق: ${st.symbol.code}\n'
            'الفريم: ${st.tf}\n'
            'عدد الشموع: ${c.length}\n\n'
            'عدد الصفقات المغلقة: ${r.total}\n'
            'الأرباح: ${r.wins}\n'
            'نسبة النجاح: $pct%\n\n'
            'نقطة التعادل مع هدف 2R: 33.3%',
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}

/// تمرير ناعم بارتداد في كل التطبيق.
class _SmoothScroll extends MaterialScrollBehavior {
  const _SmoothScroll();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}
