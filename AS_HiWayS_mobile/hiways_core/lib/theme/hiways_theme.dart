import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:intl/intl.dart';

/// Exact HiWayS by QASAS `moss` design tokens (100% synced with Web v1).
abstract final class HiwaysColors {
  static const Color moss950 = Color(0xFF141D16);
  static const Color moss900 = Color(0xFF243125);
  static const Color moss700 = Color(0xFF425742);
  static const Color moss600 = Color(0xFF536D51);
  static const Color moss400 = Color(0xFF86A181);
  static const Color moss200 = Color(0xFFCBD9C5);
  static const Color moss100 = Color(0xFFE5ECE1);
  static const Color moss50 = Color(0xFFF3F6F1);

  static const Color sand500 = Color(0xFFB8A15A);
  static const Color sand100 = Color(0xFFF7F2E3);

  static const Color clay500 = Color(0xFFC2573E);
  static const Color clay100 = Color(0xFFFCECE8);

  static const Color white = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFFAFBF9);
}

/// Calibrated motion physics, durations, and haptics tuned for 60 / 90 / 120 Hz.
abstract final class HiwaysMotion {
  static const SpringDescription sheetSpring = SpringDescription(
    mass: 1.0,
    stiffness: 320.0,
    damping: 28.0,
  );

  static const Duration micro = Duration(milliseconds: 160);
  static const Duration standard = Duration(milliseconds: 220);
  static const Duration sheet = Duration(milliseconds: 290);
  static const Duration route = Duration(milliseconds: 320);

  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeInOut = Curves.easeInOutCubic;

  static bool reduceMotion(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context);
  }

  static Duration effective(BuildContext context, Duration normal) {
    return reduceMotion(context) ? Duration.zero : normal;
  }

  static Future<void> tapSelection() async {
    await HapticFeedback.selectionClick();
  }

  static Future<void> confirmImpact() async {
    await HapticFeedback.mediumImpact();
  }

  static Future<void> sosImpact() async {
    await HapticFeedback.heavyImpact();
  }
}

/// Unlocks 90 / 120 Hz LTPO display modes on Android safely (no-op on iOS/tests).
abstract final class HiwaysDisplayMode {
  static Future<void> enableHighRefreshRate() async {
    if (kIsWeb) return;
    try {
      if (Platform.isAndroid) {
        await FlutterDisplayMode.setHighRefreshRate();
      }
    } catch (_) {
      // Safe fallback on emulators or devices without multi-refresh-rate modes.
    }
  }
}

/// Tabular currency, distance, and Bangladesh Standard Time (BST / UTC+6) formatters.
abstract final class HiwaysFormat {
  static final NumberFormat _bdtFmt = NumberFormat('#,##0', 'en_US');
  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextStyle tabularStyle(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(fontFeatures: tabular);
  }

  /// Rounds a fare to the nearest ৳5 step (matching backend FARE_STEP = 5).
  static int roundTo5(num amount) {
    return ((amount / 5.0).round() * 5);
  }

  /// Formats BDT currency as `৳#,##0` (rounded to nearest ৳5 by default).
  static String bdt(num amount, {bool round5 = false}) {
    final value = round5 ? roundTo5(amount) : amount.round();
    final sign = value < 0 ? '-' : '';
    return '$sign৳${_bdtFmt.format(value.abs())}';
  }

  static String km(num distanceKm) {
    return '${distanceKm.toStringAsFixed(distanceKm < 10 ? 1 : 0)} km';
  }

  static String minutes(num mins) {
    final total = mins.round();
    if (total < 60) return '$total min';
    final h = total ~/ 60;
    final m = total % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  /// Formats an ISO-8601 UTC timestamp in Bangladesh Standard Time (UTC+6).
  static String bstDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final bst = parsed.toUtc().add(const Duration(hours: 6));
    return DateFormat('d MMM, h:mm a').format(bst);
  }

  static String bstDate(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final bst = parsed.toUtc().add(const Duration(hours: 6));
    return DateFormat('d MMM yyyy').format(bst);
  }

  static String maskPhone(String? phone) {
    if (phone == null || phone.trim().isEmpty) return '—';
    final s = phone.trim();
    if (s.length <= 5) return '*' * s.length;
    return '${s.substring(0, 3)}${'*' * (s.length - 5)}${s.substring(s.length - 2)}';
  }
}

/// Platform-native scroll physics (bouncing on iOS, clamping on Android).
class HiwaysScrollBehavior extends MaterialScrollBehavior {
  const HiwaysScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    switch (getPlatform(context)) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        );
      default:
        return const ClampingScrollPhysics();
    }
  }
}

abstract final class HiwaysTheme {
  static const List<String> _fontFallback = <String>[
    'Noto Sans Bengali',
    'Kohinoor Bangla',
    'Hind Siliguri',
    'sans-serif',
  ];

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: HiwaysColors.moss900,
      onPrimary: HiwaysColors.white,
      primaryContainer: HiwaysColors.moss100,
      onPrimaryContainer: HiwaysColors.moss950,
      secondary: HiwaysColors.moss700,
      onSecondary: HiwaysColors.white,
      secondaryContainer: HiwaysColors.sand100,
      onSecondaryContainer: HiwaysColors.moss950,
      tertiary: HiwaysColors.sand500,
      onTertiary: HiwaysColors.moss950,
      error: HiwaysColors.clay500,
      onError: HiwaysColors.white,
      errorContainer: HiwaysColors.clay100,
      onErrorContainer: HiwaysColors.clay500,
      surface: HiwaysColors.white,
      onSurface: HiwaysColors.moss950,
      surfaceContainerLowest: HiwaysColors.white,
      surfaceContainerLow: HiwaysColors.surfaceSubtle,
      surfaceContainer: HiwaysColors.moss50,
      surfaceContainerHigh: HiwaysColors.moss100,
      surfaceContainerHighest: HiwaysColors.moss200,
      onSurfaceVariant: HiwaysColors.moss700,
      outline: HiwaysColors.moss200,
      outlineVariant: HiwaysColors.moss200,
      shadow: Color(0x14141D16),
      scrim: Color(0x66141D16),
      inverseSurface: HiwaysColors.moss950,
      onInverseSurface: HiwaysColors.moss50,
      inversePrimary: HiwaysColors.moss400,
    );

    final baseText = Typography.material2021().black.apply(
          bodyColor: HiwaysColors.moss950,
          displayColor: HiwaysColors.moss950,
          fontFamilyFallback: _fontFallback,
        );

    final textTheme = baseText.copyWith(
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.22,
      ),
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.25,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.28,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        height: 1.32,
      ),
      titleSmall: baseText.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(height: 1.45),
      bodyMedium: baseText.bodyMedium?.copyWith(height: 1.45),
      bodySmall: baseText.bodySmall?.copyWith(
        color: HiwaysColors.moss700,
        height: 1.4,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: HiwaysColors.moss50,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: HiwaysColors.moss50,
        foregroundColor: HiwaysColors.moss950,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: HiwaysColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: HiwaysColors.moss200, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: HiwaysColors.moss200,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: HiwaysColors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: HiwaysColors.clay500),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: HiwaysColors.clay500, width: 1.6),
        ),
        hintStyle: const TextStyle(color: HiwaysColors.moss400),
        labelStyle: const TextStyle(color: HiwaysColors.moss700),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: HiwaysColors.moss900,
          foregroundColor: HiwaysColors.white,
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: HiwaysColors.moss900,
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: HiwaysColors.moss200, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: HiwaysColors.moss700,
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: HiwaysColors.white,
        selectedColor: HiwaysColors.moss100,
        disabledColor: HiwaysColors.moss50,
        labelStyle: const TextStyle(
          color: HiwaysColors.moss950,
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
        secondaryLabelStyle: const TextStyle(
          color: HiwaysColors.moss950,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        side: const BorderSide(color: HiwaysColors.moss200),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: HiwaysColors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: HiwaysColors.moss100,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? HiwaysColors.moss950 : HiwaysColors.moss600,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? HiwaysColors.moss950 : HiwaysColors.moss600,
            size: 23,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: HiwaysColors.moss950,
        contentTextStyle: const TextStyle(color: HiwaysColors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: HiwaysColors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }
}
