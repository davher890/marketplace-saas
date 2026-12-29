import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Palette taken from the current Wix site.
class AppColors {
  const AppColors._();

  /// Sage green used as the page background: the exact background of the
  /// logo image (assets/images/logo.jpg), so the logo blends into the page.
  static const sage = Color(0xFFB9C9BE);

  /// Lighter sage for cards and surfaces.
  static const sageLight = Color(0xFFDCE5DF);

  /// Dark green used for the selected menu item and primary actions.
  static const forest = Color(0xFF37453B);

  /// Warm cream used for text on dark backgrounds.
  static const cream = Color(0xFFEEE4E0);

  /// Brown used in the footer.
  static const cocoa = Color(0xFF493C36);

  /// Brown of the logo's handwriting, used for titles.
  static const chocolate = Color(0xFF3E2717);

  /// Almost-black brown used for body text.
  static const ink = Color(0xFF251E1B);

  /// Dusty pink accent.
  static const mauve = Color(0xFFA5848D);

  static const surface = Color(0xFFFFFFFF);

  /// Garnet for the errors of the fields: the mauve's hue, deep enough to be
  /// read on every background (5.2:1 on [sage], 7:1 on [sageLight]). The red
  /// Material derives from the palette stays at 3.7:1 on [sage].
  static const error = Color(0xFF8C1D2F);
}

class AppTheme {
  const AppTheme._();

  /// Handwritten style used for the "Doña Galleta" wordmark.
  static TextStyle wordmark({double size = 48, Color color = AppColors.ink}) =>
      GoogleFonts.sacramento(
        fontSize: size,
        color: color,
        fontWeight: FontWeight.w600,
      );

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.forest,
      primary: AppColors.forest,
      onPrimary: AppColors.cream,
      secondary: AppColors.mauve,
      onSecondary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      surfaceContainerHighest: AppColors.sageLight,
    );

    final bodyText = GoogleFonts.ralewayTextTheme().apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    );

    // Headings use Amatic SC like the site, in the logo's brown; body text
    // uses Raleway.
    TextStyle? heading(TextStyle? base) => GoogleFonts.amaticSc(
      textStyle: base,
      fontWeight: FontWeight.w700,
      color: AppColors.chocolate,
      letterSpacing: 1.2,
    );

    final textTheme = bodyText.copyWith(
      displayLarge: heading(bodyText.displayLarge),
      displayMedium: heading(bodyText.displayMedium),
      displaySmall: heading(bodyText.displaySmall),
      headlineLarge: heading(bodyText.headlineLarge),
      headlineMedium: heading(bodyText.headlineMedium),
      headlineSmall: heading(bodyText.headlineSmall),
      titleLarge: bodyText.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    );

    bool isInvalid(Set<WidgetState> states) =>
        states.contains(WidgetState.error) &&
        !states.contains(WidgetState.disabled);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.sage,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.sage,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.forest,
          foregroundColor: AppColors.cream,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          // From the text theme, not a bare TextStyle: a button style's
          // textStyle replaces the default rather than merging with it, so a
          // bare one fell back to Roboto instead of Raleway.
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.forest,
          side: const BorderSide(color: AppColors.forest),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.forest, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.error, width: 2),
        ),
        // Also colours the floating label and the cursor.
        errorStyle: const TextStyle(color: AppColors.error),
        // In practice, no limit: without a number it's cut at one line.
        errorMaxLines: 50,
        // Any other state keeps Material's own colour.
        labelStyle: WidgetStateTextStyle.resolveWith(
          (states) => isInvalid(states)
              ? const TextStyle(color: AppColors.error)
              : const TextStyle(),
        ),
        suffixIconColor: WidgetStateColor.resolveWith(
          (states) => isInvalid(states)
              ? AppColors.error
              : states.contains(WidgetState.disabled)
              ? colorScheme.onSurface.withValues(alpha: 0.38)
              : colorScheme.onSurfaceVariant,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.forest,
        secondarySelectedColor: AppColors.forest,
        side: BorderSide.none,
        // From the text theme so chips keep Raleway (a bare TextStyle fell
        // back to Roboto). Selected chips are dark green: their text and
        // check mark must be light to be read.
        labelStyle: textTheme.labelLarge?.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.cream
                : AppColors.ink,
          ),
        ),
        checkmarkColor: AppColors.cream,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: AppColors.sageLight,
        indicatorColor: AppColors.sage,
      ),
      // Selected text (the product name, price and description can be
      // copied; text fields too) is highlighted in the mauve accent, light
      // enough for the chocolate and ink text to read through it.
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: AppColors.mauve.withValues(alpha: 0.4),
        selectionHandleColor: AppColors.forest,
        cursorColor: AppColors.forest,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.forest,
        // Raleway from the text theme, like the rest of the body text.
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: AppColors.cream,
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
