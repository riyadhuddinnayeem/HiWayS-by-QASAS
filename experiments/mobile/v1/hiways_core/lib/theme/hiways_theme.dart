import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// HiWayS dull-green brand palette (100% synced with Web Tailwind tokens).
class HiwaysColors {
  static const moss950 = Color(0xFF141D16);
  static const moss900 = Color(0xFF243125);
  static const moss700 = Color(0xFF425742);
  static const moss600 = Color(0xFF536D51);
  static const moss400 = Color(0xFF86A181);
  static const moss200 = Color(0xFFCBD9C5);
  static const moss100 = Color(0xFFE5ECE1);
  static const moss50 = Color(0xFFF3F6F1);
  static const sand500 = Color(0xFFB8A15A);
  static const sand100 = Color(0xFFF7F2E3);
  static const clay500 = Color(0xFFC2573E);
  static const clay100 = Color(0xFFFCECE8);
}

final _bdtFmt = NumberFormat('#,##0', 'en_US');

String formatBdt(num? amount) {
  if (amount == null) return '৳0';
  final neg = amount < 0;
  final absVal = amount.abs().round();
  return '${neg ? '-' : ''}৳${_bdtFmt.format(absVal)}';
}

ThemeData buildHiwaysTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: HiwaysColors.moss700,
    primary: HiwaysColors.moss900,
    onPrimary: Colors.white,
    secondary: HiwaysColors.moss600,
    onSecondary: Colors.white,
    surface: Colors.white,
    onSurface: HiwaysColors.moss950,
    error: HiwaysColors.clay500,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: HiwaysColors.moss50,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: HiwaysColors.moss950,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: HiwaysColors.moss950,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: HiwaysColors.moss200),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: HiwaysColors.moss200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: HiwaysColors.moss200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: HiwaysColors.moss700, width: 1.6),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: HiwaysColors.moss900,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HiwaysColors.moss900,
        side: const BorderSide(color: HiwaysColors.moss400),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: HiwaysColors.moss100,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final active = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? HiwaysColors.moss900 : HiwaysColors.moss600,
        );
      }),
    ),
  );
}
