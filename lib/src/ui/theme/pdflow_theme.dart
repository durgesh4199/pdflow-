import 'package:flutter/material.dart';

import 'nocturne.dart';

/// The spec's type scale. Inter over Inter — Nocturne's own pairing.
///
/// Reading mode stays in Inter rather than importing a foreign serif; only
/// measure and line height grow.
///
/// Sizes are transcribed literally: the spec's `34px / 1.15` becomes
/// `fontSize: 34, height: 1.15`, since a CSS pixel and a Flutter logical pixel
/// are the same unit here.
abstract final class PdflowType {
  static const family = 'Inter';

  /// Splash, onboarding headline.
  static const display = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 34,
    height: 1.15,
    letterSpacing: -0.51, // -.015em
  );

  /// Screen titles.
  static const headline = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 28,
    height: 1.15,
    letterSpacing: -0.28,
  );

  /// Section headers, dialog and card titles.
  static const title = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 18,
    height: 1.2,
  );

  /// UI copy, list items.
  static const body = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w400,
    fontSize: 15,
    height: 1.55,
  );

  /// In-document reading mode — wider measure, taller line.
  static const reading = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w400,
    fontSize: 17,
    height: 1.65,
  );

  /// Buttons, tabs, segmented control.
  static const label = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 13,
    height: 1.2,
  );

  /// Metadata, timestamps, kickers.
  static const caption = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w400,
    fontSize: 11,
    height: 1.4,
  );

  /// The uppercase accent kicker above a section ("APPEARANCE", "RECENTLY
  /// ADDED"). Letter-spacing is the spec's `.08em` at 11px.
  static const kicker = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    height: 1.4,
    letterSpacing: 0.88,
  );
}

/// Builds the app theme from the Nocturne tokens.
///
/// The `ColorScheme` fields follow the spec's own Flutter mapping table, with
/// one necessary translation: the spec assigns the ground to
/// `colorScheme.background` and the raised fill to `colorScheme.surface`, but
/// Material 3 has since retired `background` and made `surface` mean the ground.
/// So the ground lands on `surface` and the raised fill on `surfaceContainer` —
/// the same two colours in the same two roles, under Material's current names.
///
/// The spec's note about `outline` is kept as written: it uses solid `#3f424d`
/// as a stand-in for the 16%-alpha divider, because an alpha colour blends
/// unpredictably against Material's own compositing.
ThemeData buildPdflowTheme() {
  const scheme = ColorScheme.dark(
    surface: Nocturne.bg,
    onSurface: Nocturne.textPrimary,
    surfaceContainer: Nocturne.surfaceRaised,
    surfaceContainerHighest: Nocturne.surfaceRaised,
    primary: Nocturne.accent,
    onPrimary: Nocturne.bg,
    primaryContainer: Nocturne.accentTagBg,
    onPrimaryContainer: Nocturne.accentTagText,
    secondaryContainer: Nocturne.neutralTagBg,
    onSecondaryContainer: Color(0xfff3f5fe),
    outline: Nocturne.neutralTagBg,
    outlineVariant: Nocturne.divider,
    error: Nocturne.error,
    onError: Nocturne.bg,
  );

  final textTheme = const TextTheme(
    displayLarge: PdflowType.display,
    displayMedium: PdflowType.display,
    headlineLarge: PdflowType.headline,
    headlineMedium: PdflowType.headline,
    titleLarge: PdflowType.title,
    titleMedium: PdflowType.title,
    bodyLarge: PdflowType.reading,
    bodyMedium: PdflowType.body,
    labelLarge: PdflowType.label,
    labelMedium: PdflowType.label,
    bodySmall: PdflowType.caption,
    labelSmall: PdflowType.caption,
  ).apply(bodyColor: Nocturne.textPrimary, displayColor: Nocturne.textPrimary);

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Nocturne.bg,
    canvasColor: Nocturne.bg,
    fontFamily: PdflowType.family,
    textTheme: textTheme,
    // Nocturne draws its own edges; Material's tonal elevation would tint the
    // surface a lighter shade per level, which the system explicitly forbids.
    applyElevationOverlayColor: false,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: const DividerThemeData(
      color: Nocturne.divider,
      thickness: 1,
      space: 1,
    ),
    iconTheme: const IconThemeData(color: Nocturne.textPrimary, size: 20),
    appBarTheme: const AppBarTheme(
      backgroundColor: Nocturne.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: PdflowType.title,
      iconTheme: IconThemeData(color: Nocturne.textPrimary, size: 20),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Nocturne.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Nocturne.surfaceRaised,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Nocturne.radiusLg),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Nocturne.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: Nocturne.borderLg),
      titleTextStyle: PdflowType.title,
      contentTextStyle: PdflowType.body,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Nocturne.neutralTagBg,
      contentTextStyle: TextStyle(
        fontFamily: PdflowType.family,
        fontSize: 13,
        height: 1.4,
        color: Color(0xfff3f5fe),
      ),
      actionTextColor: Nocturne.accent,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: Nocturne.borderMd),
    ),
    switchTheme: SwitchThemeData(
      // The spec's switch: accent track when on, a dark knob punched out of it;
      // divider-grey track when off with a light knob.
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Nocturne.bg
            : Nocturne.textPrimary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Nocturne.accent
            : Nocturne.divider,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackOutlineWidth: const WidgetStatePropertyAll(0),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Nocturne.accent,
      selectionColor: Color(0x4c9184d9),
      selectionHandleColor: Nocturne.accent,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Nocturne.accent,
      linearTrackColor: Nocturne.divider,
      circularTrackColor: Colors.transparent,
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
        color: Nocturne.neutralTagBg,
        borderRadius: Nocturne.borderSm,
      ),
      textStyle: PdflowType.caption,
    ),
  );
}
