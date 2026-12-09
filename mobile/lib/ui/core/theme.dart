import 'package:flutter/material.dart';

/// Brand colors from design/palette.json (rules in docs/BRAND.md).
/// The only place in the app where colors are written by hand.
abstract final class ButineColors {
  static const honey = Color(0xFFF2A93B);
  static const honeyDeep = Color(0xFFB9781A);
  static const anthracite = Color(0xFF2B2520);
  static const offwhite = Color(0xFFFAF6EE);
  static const night = Color(0xFF1C1815);
  static const greyLight = Color(0xFF766C62);
  static const greyDark = Color(0xFFA39A90);
  static const error = Color(0xFFA23B4E);
  static const errorDark = Color(0xFFE97F86);
  static const errorTint = Color(0xFFF7E7E6);
  static const errorTintDark = Color(0xFF3A2326);
  static const appBackground = Color(0xFFF4F4F2);
  static const card = Color(0xFFFFFFFF);
  static const cardDark = Color(0xFF27221E);
  static const line = Color(0xFFE4E3DF);
  static const lineDark = Color(0xFF3A332D);
  static const honeyTint = Color(0xFFFDF0D5);
  static const honeyText = Color(0xFF6E4608);
  static const honeyTintDark = Color(0xFF3A2D1A);

  /// Behind a sheet: black at 35%.
  static const scrim = Color(0x59000000);
}

/// Interface font; papers (titles, abstracts) use [paperFontFamily].
const uiFontFamily = 'Inter';
const paperFontFamily = 'Literata';

/// The "New" dot: the theme's honey highlight ([ColorScheme.tertiary]).
Color newSignalColor(ColorScheme scheme) => scheme.tertiary;

final lightTheme = _theme(
  Brightness.light,
  background: ButineColors.appBackground,
  card: ButineColors.card,
  line: ButineColors.line,
  text: ButineColors.anthracite,
  metadata: ButineColors.greyLight,
  // Honey fails as text on the light background, so the primary stays anthracite.
  primary: ButineColors.anthracite,
  onPrimary: ButineColors.offwhite,
  // Honey is 1.8:1 on the light background: deep honey, large text or graphics only.
  highlight: ButineColors.honeyDeep,
  tagTint: ButineColors.honeyTint,
  tagText: ButineColors.honeyText,
  selected: ButineColors.anthracite,
  onSelected: ButineColors.offwhite,
  error: ButineColors.error,
  onError: ButineColors.offwhite,
  errorTint: ButineColors.errorTint,
);

final darkTheme = _theme(
  Brightness.dark,
  background: ButineColors.night,
  card: ButineColors.cardDark,
  line: ButineColors.lineDark,
  text: ButineColors.offwhite,
  metadata: ButineColors.greyDark,
  primary: ButineColors.honey,
  onPrimary: ButineColors.anthracite,
  highlight: ButineColors.honey,
  tagTint: ButineColors.honeyTintDark,
  tagText: ButineColors.honey,
  selected: ButineColors.offwhite,
  onSelected: ButineColors.night,
  error: ButineColors.errorDark,
  onError: ButineColors.night,
  errorTint: ButineColors.errorTintDark,
);

ThemeData _theme(
  Brightness brightness, {
  required Color background,
  required Color card,
  required Color line,
  required Color text,
  required Color metadata,
  required Color primary,
  required Color onPrimary,
  required Color highlight,
  required Color tagTint,
  required Color tagText,
  required Color selected,
  required Color onSelected,
  required Color error,
  required Color onError,
  required Color errorTint,
}) {
  // The seed fills the tones we don't set (surface containers…) with warm neutrals.
  final scheme =
      ColorScheme.fromSeed(
        seedColor: ButineColors.honey,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.neutral,
      ).copyWith(
        surface: background,
        // Cards sit on the background, without a border.
        surfaceContainerLow: card,
        onSurface: text,
        onSurfaceVariant: metadata,
        outline: metadata,
        outlineVariant: line,
        primary: primary,
        onPrimary: onPrimary,
        // Honey as a fill: main button, always with dark text.
        primaryContainer: ButineColors.honey,
        onPrimaryContainer: ButineColors.anthracite,
        // Honey highlight: section titles, key figures, active tab icon (not its label), New signal.
        tertiary: highlight,
        // Drawer tag on a paper: honey tint.
        tertiaryContainer: tagTint,
        onTertiaryContainer: tagText,
        // Selected (the mockups' --accent, not honey): selected pill, chosen
        // icon, avatar.
        inverseSurface: selected,
        onInverseSurface: onSelected,
        error: error,
        onError: onError,
        errorContainer: errorTint,
        onErrorContainer: error,
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    cardTheme: CardThemeData(color: card, elevation: 0),
    fontFamily: uiFontFamily,
    // ButineSheet draws its own floating panel over the scrim.
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
      modalBarrierColor: ButineColors.scrim,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
      ),
    ),
  );
}
