import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_radius.dart';

/// Minimum size for any interactive element.
const double kMinTouchTarget = 48;

abstract final class AppTheme {
  static const String fontFamily = 'ReadexPro';

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.pink,
      onPrimary: AppColors.ink,
      primaryContainer: AppColors.pink,
      onPrimaryContainer: AppColors.ink,
      secondary: AppColors.lavenderDark,
      onSecondary: AppColors.ink,
      secondaryContainer: AppColors.lavender,
      onSecondaryContainer: AppColors.ink,
      tertiary: AppColors.teal,
      onTertiary: AppColors.white,
      tertiaryContainer: AppColors.mustard,
      onTertiaryContainer: AppColors.ink,
      error: AppColors.error,
      onError: AppColors.white,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.mutedText,
      outline: AppColors.mutedText,
      outlineVariant: AppColors.outline,
      inverseSurface: AppColors.ink,
      onInverseSurface: AppColors.white,
      inversePrimary: AppColors.pink,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: AppColors.background,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );

    final textTheme = _textTheme(base.textTheme);

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: AppColors.white,
          minimumSize: const Size(64, kMinTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: const StadiumBorder(),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(64, kMinTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: const StadiumBorder(),
          side: const BorderSide(color: AppColors.ink, width: 1.5),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.teal,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          foregroundColor: AppColors.ink,
          selectedForegroundColor: AppColors.ink,
          selectedBackgroundColor: AppColors.pink,
          side: const BorderSide(color: AppColors.ink, width: 1.5),
          minimumSize: const Size(64, kMinTouchTarget),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        labelStyle: textTheme.bodyLarge?.copyWith(color: AppColors.mutedText),
        floatingLabelStyle: textTheme.bodyLarge?.copyWith(
          color: AppColors.ink,
          fontWeight: FontWeight.w600,
        ),
        helperStyle: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
        helperMaxLines: 3,
        errorStyle: textTheme.bodySmall?.copyWith(color: AppColors.error),
        errorMaxLines: 3,
        border: const OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: AppColors.outline, width: 1.5),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: AppColors.outline, width: 1.5),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: AppColors.ink, width: 2),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: AppColors.error, width: 1.5),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: AppColors.error, width: 2),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.ink,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.white,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
      ),
    );
  }

  static TextTheme _textTheme(TextTheme base) {
    TextStyle? style(TextStyle? s, FontWeight weight) =>
        s?.copyWith(fontWeight: weight, color: AppColors.ink);

    return base.copyWith(
      displayLarge: style(base.displayLarge, FontWeight.w700),
      displayMedium: style(base.displayMedium, FontWeight.w700),
      displaySmall: style(base.displaySmall, FontWeight.w700),
      headlineLarge: style(base.headlineLarge, FontWeight.w700),
      headlineMedium: style(base.headlineMedium, FontWeight.w700),
      headlineSmall: style(base.headlineSmall, FontWeight.w700),
      titleLarge: style(base.titleLarge, FontWeight.w700),
      titleMedium: style(base.titleMedium, FontWeight.w600),
      titleSmall: style(base.titleSmall, FontWeight.w600),
      bodyLarge: style(base.bodyLarge, FontWeight.w400),
      bodyMedium: style(base.bodyMedium, FontWeight.w400),
      bodySmall: style(base.bodySmall, FontWeight.w400),
      labelLarge: style(base.labelLarge, FontWeight.w600),
      labelMedium: style(base.labelMedium, FontWeight.w500),
      labelSmall: style(base.labelSmall, FontWeight.w500),
    );
  }
}
