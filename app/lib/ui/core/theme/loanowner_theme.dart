import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// LoanOwner — Orchard Amber Design System Tokens
class LoanOwnerColors {
  LoanOwnerColors._();

  // Light palette (exact Stitch tokens)
  static const Color lightPrimary = Color(0xFF903F00);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightPrimaryContainer = Color(0xFFB45309);
  static const Color lightOnPrimaryContainer = Color(0xFFFFF1EB);
  static const Color lightSecondary = Color(0xFF176B4B);
  static const Color lightOnSecondary = Color(0xFFFFFFFF);
  static const Color lightSecondaryContainer = Color(0xFFA1F0C7);
  static const Color lightOnSecondaryContainer = Color(0xFF1D704F);
  static const Color lightTertiary = Color(0xFF005998);
  static const Color lightOnTertiary = Color(0xFFFFFFFF);
  static const Color lightTertiaryContainer = Color(0xFF0072C0);
  static const Color lightOnTertiaryContainer = Color(0xFFEEF3FF);
  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Color(0xFFFFFFFF);
  static const Color lightErrorContainer = Color(0xFFFFDAD6);
  static const Color lightOnErrorContainer = Color(0xFF93000A);
  static const Color lightSurface = Color(0xFFFFF8F6);
  static const Color lightSurfaceDim = Color(0xFFEAD6CD);
  static const Color lightSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainerLow = Color(0xFFFFF1EB);
  static const Color lightSurfaceContainer = Color(0xFFFEEAE1);
  static const Color lightSurfaceContainerHigh = Color(0xFFF8E4DB);
  static const Color lightSurfaceContainerHighest = Color(0xFFF2DFD6);
  static const Color lightOnSurface = Color(0xFF231914);
  static const Color lightSurfaceVariant = Color(0xFFFADDCE);
  static const Color lightOnSurfaceVariant = Color(0xFF564338);
  static const Color lightOutline = Color(0xFF897267);
  static const Color lightOutlineVariant = Color(0xFFDDC1B3);
  static const Color lightInverseSurface = Color(0xFF3A2E28);
  static const Color lightInverseOnSurface = Color(0xFFFFEDE5);
  static const Color lightInversePrimary = Color(0xFFFFB68E);

  // Dark palette (exact Stitch tokens)
  static const Color darkPrimary = Color(0xFFFFB68E);
  static const Color darkOnPrimary = Color(0xFF532200);
  static const Color darkPrimaryContainer = Color(0xFFB45309);
  static const Color darkOnPrimaryContainer = Color(0xFFFFF1EB);
  static const Color darkSecondary = Color(0xFF88D6AF);
  static const Color darkOnSecondary = Color(0xFF003824);
  static const Color darkSecondaryContainer = Color(0xFF005F3F);
  static const Color darkOnSecondaryContainer = Color(0xFF88D6AE);
  static const Color darkTertiary = Color(0xFF9FCAFF);
  static const Color darkOnTertiary = Color(0xFF003259);
  static const Color darkTertiaryContainer = Color(0xFF0072C0);
  static const Color darkOnTertiaryContainer = Color(0xFFEEF3FF);
  static const Color darkError = Color(0xFFFFB4AB);
  static const Color darkOnError = Color(0xFF690005);
  static const Color darkErrorContainer = Color(0xFF93000A);
  static const Color darkOnErrorContainer = Color(0xFFFFDAD6);
  static const Color darkSurface = Color(0xFF1B110C);
  static const Color darkSurfaceBright = Color(0xFF433731);
  static const Color darkSurfaceContainerLowest = Color(0xFF150C08);
  static const Color darkSurfaceContainerLow = Color(0xFF231914);
  static const Color darkSurfaceContainer = Color(0xFF281D18);
  static const Color darkSurfaceContainerHigh = Color(0xFF332822);
  static const Color darkSurfaceContainerHighest = Color(0xFF3E322C);
  static const Color darkOnSurface = Color(0xFFF2DFD6);
  static const Color darkSurfaceVariant = Color(0xFF564338);
  static const Color darkOnSurfaceVariant = Color(0xFFDDC1B3);
  static const Color darkOutline = Color(0xFFA48C7F);
  static const Color darkOutlineVariant = Color(0xFF564338);
  static const Color darkInverseSurface = Color(0xFFF2DFD6);
  static const Color darkInverseOnSurface = Color(0xFF3A2E28);
  static const Color darkInversePrimary = Color(0xFF9B4500);
}

class LoanOwnerSpacing {
  LoanOwnerSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double section = 32;
}

class LoanOwnerRadius {
  LoanOwnerRadius._();

  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double full = 9999;
}

class LoanOwnerTheme {
  LoanOwnerTheme._();

  static TextStyle monoMd(BuildContext context, {Color? color}) {
    final cs = Theme.of(context).colorScheme;
    return GoogleFonts.jetBrainsMono(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 20 / 14,
      color: color ?? cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static TextStyle monoSm(BuildContext context, {Color? color}) {
    final cs = Theme.of(context).colorScheme;
    return GoogleFonts.jetBrainsMono(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 16 / 12,
      color: color ?? cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static TextStyle headline(
    BuildContext context, {
    double fontSize = 24,
    Color? color,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    final cs = Theme.of(context).colorScheme;
    return GoogleFonts.fredoka(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static TextTheme _buildTextTheme(Color onSurface, Color onSurfaceVariant) {
    final fredoka = GoogleFonts.fredokaTextTheme();
    final varela = GoogleFonts.varelaRoundTextTheme();

    return TextTheme(
      displayLarge: fredoka.displayLarge?.copyWith(
        fontSize: 40,
        fontWeight: FontWeight.w600,
        height: 46 / 40,
        letterSpacing: -0.5,
        color: onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      displayMedium: fredoka.displayMedium?.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w600,
        height: 36 / 30,
        letterSpacing: -0.25,
        color: onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineLarge: fredoka.headlineLarge?.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        height: 38 / 32,
        letterSpacing: -0.25,
        color: onSurface,
      ),
      headlineMedium: fredoka.headlineMedium?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        height: 30 / 24,
        color: onSurface,
      ),
      headlineSmall: fredoka.headlineSmall?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 26 / 20,
        color: onSurface,
      ),
      titleLarge: varela.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 24 / 18,
        color: onSurface,
      ),
      titleMedium: varela.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 22 / 16,
        color: onSurface,
      ),
      titleSmall: varela.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: 0.1,
        color: onSurface,
      ),
      bodyLarge: varela.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 24 / 16,
        color: onSurface,
      ),
      bodyMedium: varela.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: onSurface,
      ),
      bodySmall: varela.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
        letterSpacing: 0.1,
        color: onSurfaceVariant,
      ),
      labelLarge: varela.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: 0.1,
        color: onSurface,
      ),
      labelMedium: varela.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.25,
        color: onSurface,
      ),
      labelSmall: varela.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        height: 14 / 11,
        letterSpacing: 0.3,
        color: onSurfaceVariant,
      ),
    );
  }

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: LoanOwnerColors.lightPrimary,
      onPrimary: LoanOwnerColors.lightOnPrimary,
      primaryContainer: LoanOwnerColors.lightPrimaryContainer,
      onPrimaryContainer: LoanOwnerColors.lightOnPrimaryContainer,
      secondary: LoanOwnerColors.lightSecondary,
      onSecondary: LoanOwnerColors.lightOnSecondary,
      secondaryContainer: LoanOwnerColors.lightSecondaryContainer,
      onSecondaryContainer: LoanOwnerColors.lightOnSecondaryContainer,
      tertiary: LoanOwnerColors.lightTertiary,
      onTertiary: LoanOwnerColors.lightOnTertiary,
      tertiaryContainer: LoanOwnerColors.lightTertiaryContainer,
      onTertiaryContainer: LoanOwnerColors.lightOnTertiaryContainer,
      error: LoanOwnerColors.lightError,
      onError: LoanOwnerColors.lightOnError,
      errorContainer: LoanOwnerColors.lightErrorContainer,
      onErrorContainer: LoanOwnerColors.lightOnErrorContainer,
      surface: LoanOwnerColors.lightSurface,
      onSurface: LoanOwnerColors.lightOnSurface,
      surfaceDim: LoanOwnerColors.lightSurfaceDim,
      surfaceBright: LoanOwnerColors.lightSurface,
      surfaceContainerLowest: LoanOwnerColors.lightSurfaceContainerLowest,
      surfaceContainerLow: LoanOwnerColors.lightSurfaceContainerLow,
      surfaceContainer: LoanOwnerColors.lightSurfaceContainer,
      surfaceContainerHigh: LoanOwnerColors.lightSurfaceContainerHigh,
      surfaceContainerHighest: LoanOwnerColors.lightSurfaceContainerHighest,
      onSurfaceVariant: LoanOwnerColors.lightOnSurfaceVariant,
      outline: LoanOwnerColors.lightOutline,
      outlineVariant: LoanOwnerColors.lightOutlineVariant,
      inverseSurface: LoanOwnerColors.lightInverseSurface,
      onInverseSurface: LoanOwnerColors.lightInverseOnSurface,
      inversePrimary: LoanOwnerColors.lightInversePrimary,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    return _buildTheme(colorScheme);
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: LoanOwnerColors.darkPrimary,
      onPrimary: LoanOwnerColors.darkOnPrimary,
      primaryContainer: LoanOwnerColors.darkPrimaryContainer,
      onPrimaryContainer: LoanOwnerColors.darkOnPrimaryContainer,
      secondary: LoanOwnerColors.darkSecondary,
      onSecondary: LoanOwnerColors.darkOnSecondary,
      secondaryContainer: LoanOwnerColors.darkSecondaryContainer,
      onSecondaryContainer: LoanOwnerColors.darkOnSecondaryContainer,
      tertiary: LoanOwnerColors.darkTertiary,
      onTertiary: LoanOwnerColors.darkOnTertiary,
      tertiaryContainer: LoanOwnerColors.darkTertiaryContainer,
      onTertiaryContainer: LoanOwnerColors.darkOnTertiaryContainer,
      error: LoanOwnerColors.darkError,
      onError: LoanOwnerColors.darkOnError,
      errorContainer: LoanOwnerColors.darkErrorContainer,
      onErrorContainer: LoanOwnerColors.darkOnErrorContainer,
      surface: LoanOwnerColors.darkSurface,
      onSurface: LoanOwnerColors.darkOnSurface,
      surfaceDim: LoanOwnerColors.darkSurface,
      surfaceBright: LoanOwnerColors.darkSurfaceBright,
      surfaceContainerLowest: LoanOwnerColors.darkSurfaceContainerLowest,
      surfaceContainerLow: LoanOwnerColors.darkSurfaceContainerLow,
      surfaceContainer: LoanOwnerColors.darkSurfaceContainer,
      surfaceContainerHigh: LoanOwnerColors.darkSurfaceContainerHigh,
      surfaceContainerHighest: LoanOwnerColors.darkSurfaceContainerHighest,
      onSurfaceVariant: LoanOwnerColors.darkOnSurfaceVariant,
      outline: LoanOwnerColors.darkOutline,
      outlineVariant: LoanOwnerColors.darkOutlineVariant,
      inverseSurface: LoanOwnerColors.darkInverseSurface,
      onInverseSurface: LoanOwnerColors.darkInverseOnSurface,
      inversePrimary: LoanOwnerColors.darkInversePrimary,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    return _buildTheme(colorScheme);
  }

  static ThemeData _buildTheme(ColorScheme cs) {
    final textTheme = _buildTextTheme(cs.onSurface, cs.onSurfaceVariant);

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: cs.surface,
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: cs.surfaceContainerLowest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LoanOwnerRadius.xl),
          side: BorderSide(color: cs.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.primary,
          backgroundColor: cs.surfaceContainerLowest,
          side: BorderSide(color: cs.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          borderSide: BorderSide(color: cs.primary, width: 1.8),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: cs.outline),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? cs.primary : null,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? cs.onPrimary : cs.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? cs.primary : cs.surfaceContainerHigh,
        ),
      ),
    );
  }
}
