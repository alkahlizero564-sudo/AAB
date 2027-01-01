import 'package:flutter/material.dart';

/// سمة "TradingView Pro Dark" — موحدة لكل واجهات التطبيق.
class AppColors {
  static const bg = Color(0xFF131722);
  static const surface = Color(0xFF0F131D);
  static const card = Color(0xFF171C28);
  static const border = Color(0xFF283246);
  static const text = Color(0xFFE6EDF3);
  static const muted = Color(0xFF8492A6);
  static const up = Color(0xFF089981); // أخضر تداول
  static const down = Color(0xFFF23645); // أحمر تداول
  static const accent = Color(0xFF2962FF); // أزرق كهربائي
  static const gold = Color(0xFF60A5FA); // أزرق فاتح للعناصر البارزة
  static const onAccent = Color(0xFFFFFFFF); // نص أبيض فوق الأزرق
  static const goldGrad = LinearGradient(
    colors: [Color(0xFF3B82F6), Color(0xFF2962FF), Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // لوحة TradingView Pro Dark لمنصة الشارت ولوحة المؤشرات
  static const tvBg = Color(0xFF131722);
  static const tvSurface = Color(0xFF10141F);
  static const tvPanel = Color(0xFF171C28);
  static const tvCard = Color(0xFF1E2433);
  static const tvBorder = Color(0xFF2A3347);
  static const tvBorderSoft = Color(0xFF1F2738);
  static const tvBlue = Color(0xFF2962FF);
  static const tvBlueLight = Color(0xFF60A5FA);
  static const tvUp = Color(0xFF089981);
  static const tvDown = Color(0xFFF23645);
  static const tvMuted = Color(0xFF8492A6);
  static const tvDim = Color(0xFF5C677D);
}

ThemeData buildTheme() {
  const r12 = BorderRadius.all(Radius.circular(10));
  return ThemeData(
    useMaterial3: true,
    cardColor: AppColors.card,
    dialogBackgroundColor: AppColors.surface,
    brightness: Brightness.dark,
    fontFamily: 'Cairo',
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.onAccent,
      secondary: AppColors.gold,
      onSecondary: AppColors.onAccent,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.down,
      outline: AppColors.border,
    ),
    dividerColor: AppColors.border,
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 0.6),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
          fontFamily: 'Cairo', fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text),
    ),
    drawerTheme: const DrawerThemeData(backgroundColor: AppColors.surface),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface, surfaceTintColor: Colors.transparent),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.accent.withOpacity(0.18),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? AppColors.accent : AppColors.muted)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
          fontFamily: 'Cairo',
          fontSize: 10.5,
          height: 1.1,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? AppColors.accent : AppColors.muted)),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: AppColors.accent,
      side: BorderSide(color: AppColors.border),
      shape: StadiumBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(borderRadius: r12)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          shape: const RoundedRectangleBorder(borderRadius: r12)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.gold,
          side: const BorderSide(color: AppColors.accent),
          shape: const RoundedRectangleBorder(borderRadius: r12)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.gold),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.onAccent : AppColors.muted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.accent : AppColors.card),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AppColors.accent,
      thumbColor: AppColors.gold,
      inactiveTrackColor: AppColors.border,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.accent),
    // انتقالات الصفحات: تكبير ناعم
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.card,
      contentTextStyle: const TextStyle(fontFamily: 'Cairo', color: AppColors.text, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.accent.withOpacity(0.6))),
      actionTextColor: AppColors.gold,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
      textStyle: const TextStyle(fontFamily: 'Cairo', color: AppColors.text, fontSize: 12),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      suffixIconColor: AppColors.muted,
      prefixIconColor: AppColors.muted,
      hintStyle: TextStyle(color: AppColors.muted, fontSize: 13),
      labelStyle: TextStyle(color: AppColors.muted, fontSize: 13),
      border: OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: AppColors.border)),
      enabledBorder:
          OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: AppColors.border)),
      focusedBorder:
          OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: AppColors.accent)),
    ),
  );
}
