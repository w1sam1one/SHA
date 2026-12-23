import 'package:flutter/material.dart';

/// The colours of the SHA design, as a theme extension (F17): [dark], the
/// design's first theme, and [light]. Widgets read the current one with
/// `context.sha`. Every colour in the app is defined here; the contrast of
/// each pair that is used together is checked in test/ui/contrast_test.dart.
@immutable
final class ShaColors extends ThemeExtension<ShaColors> {
  const ShaColors({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.navBar,
    required this.divider,
    required this.outline,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.warningContainer,
    required this.fieldBorder,
    required this.danger,
    required this.dangerContainer,
    required this.qrBackground,
    required this.qrForeground,
    required this.bubbleOutgoingText,
    required this.bubbleOutgoingMeta,
    required this.bubbleIncomingMeta,
    required this.scrim,
  });

  static const dark = ShaColors(
    brightness: Brightness.dark,
    background: Color(0xFF0E1316),
    surface: Color(0xFF192024),
    surfaceHigh: Color(0xFF232A2E),
    navBar: Color(0xFF151B1E),
    divider: Color(0xFF1C2327),
    outline: Color(0xFF3C4549),
    primary: Color(0xFF9DCBF7),
    onPrimary: Color(0xFF0A3150),
    primaryContainer: Color(0xFF1F4868),
    onPrimaryContainer: Color(0xFFD2E6FF),
    text: Color(0xFFE2E4E6),
    textSecondary: Color(0xFFBCC5CB),
    textMuted: Color(0xFF98A1A7),
    success: Color(0xFF86D6A0),
    onSuccess: Color(0xFF0D2B18),
    warning: Color(0xFFEFC27B),
    warningContainer: Color(0xFF3B2D14),
    fieldBorder: Color(0xFF889197),
    danger: Color(0xFFF2B8B5),
    dangerContainer: Color(0xFF3B1A19),
    qrBackground: Color(0xFFF4F6F7),
    qrForeground: Color(0xFF0E1316),
    bubbleOutgoingText: Color(0xFFE6F0FC),
    bubbleOutgoingMeta: Color(0xFFA9C7E6),
    bubbleIncomingMeta: Color(0xFFA3ACB2),
    scrim: Color(0x99060A0B),
  );

  /// The light theme (F17): the same roles, with the same contrast rules.
  static const light = ShaColors(
    brightness: Brightness.light,
    background: Color(0xFFF6F8F9),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE8EDF0),
    navBar: Color(0xFFEDF1F3),
    divider: Color(0xFFDCE3E7),
    outline: Color(0xFFC2CBD0),
    primary: Color(0xFF1C5D8C),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD2E5F7),
    onPrimaryContainer: Color(0xFF0A3150),
    text: Color(0xFF161C1F),
    textSecondary: Color(0xFF3D474D),
    textMuted: Color(0xFF566167),
    success: Color(0xFF1D6A39),
    onSuccess: Color(0xFFFFFFFF),
    warning: Color(0xFF734800),
    warningContainer: Color(0xFFFBEACB),
    fieldBorder: Color(0xFF6A757B),
    danger: Color(0xFFA3231D),
    dangerContainer: Color(0xFFFBE0DE),
    qrBackground: Color(0xFFFFFFFF),
    qrForeground: Color(0xFF0E1316),
    bubbleOutgoingText: Color(0xFF0A2740),
    bubbleOutgoingMeta: Color(0xFF36536E),
    bubbleIncomingMeta: Color(0xFF4E595F),
    scrim: Color(0x99060A0B),
  );

  /// "Svartvitt" for one chat (F18): darker, in grey, black and white. The
  /// colours that mean something keep their colour: green for "verified in
  /// person" (lib/ui/trust_display.dart), and the warning and danger colours.
  static const monochrome = ShaColors(
    brightness: Brightness.dark,
    background: Color(0xFF000000),
    surface: Color(0xFF0E0E0E),
    surfaceHigh: Color(0xFF1B1B1B),
    navBar: Color(0xFF080808),
    divider: Color(0xFF1E1E1E),
    outline: Color(0xFF3A3A3A),
    primary: Color(0xFFE6E6E6),
    onPrimary: Color(0xFF000000),
    primaryContainer: Color(0xFF2E2E2E),
    onPrimaryContainer: Color(0xFFF2F2F2),
    text: Color(0xFFEDEDED),
    textSecondary: Color(0xFFC2C2C2),
    textMuted: Color(0xFF9E9E9E),
    success: Color(0xFF86D6A0),
    onSuccess: Color(0xFF0D2B18),
    warning: Color(0xFFEFC27B),
    warningContainer: Color(0xFF3B2D14),
    fieldBorder: Color(0xFF8C8C8C),
    danger: Color(0xFFF2B8B5),
    dangerContainer: Color(0xFF3B1A19),
    qrBackground: Color(0xFFF4F6F7),
    qrForeground: Color(0xFF0E1316),
    bubbleOutgoingText: Color(0xFFF2F2F2),
    bubbleOutgoingMeta: Color(0xFFBDBDBD),
    bubbleIncomingMeta: Color(0xFFA6A6A6),
    scrim: Color(0x99000000),
  );

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color navBar;
  final Color divider;
  final Color outline;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color success;
  final Color onSuccess;
  final Color warning;

  /// Background for device-protection warnings (with [warning] text).
  final Color warningContainer;

  /// Border of outlined text fields and buttons: at least 3:1 on the
  /// background, the navigation bar and the surfaces (the theme [outline]
  /// is fainter).
  final Color fieldBorder;

  /// Destructive, irreversible actions only.
  final Color danger;
  final Color dangerContainer;
  final Color qrBackground;

  /// The QR code's modules and the text on its card: dark in every theme,
  /// so that the code can be scanned (review of #91).
  final Color qrForeground;
  final Color bubbleOutgoingText;
  final Color bubbleOutgoingMeta;
  final Color bubbleIncomingMeta;

  /// Darkens what is behind the scanner's frame.
  final Color scrim;

  /// The colours of the theme around [context], or [dark] if it has none.
  static ShaColors of(BuildContext context) =>
      Theme.of(context).extension<ShaColors>() ?? dark;

  @override
  ShaColors copyWith() => this;

  @override
  ShaColors lerp(ShaColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return ShaColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      navBar: l(navBar, other.navBar),
      divider: l(divider, other.divider),
      outline: l(outline, other.outline),
      primary: l(primary, other.primary),
      onPrimary: l(onPrimary, other.onPrimary),
      primaryContainer: l(primaryContainer, other.primaryContainer),
      onPrimaryContainer: l(onPrimaryContainer, other.onPrimaryContainer),
      text: l(text, other.text),
      textSecondary: l(textSecondary, other.textSecondary),
      textMuted: l(textMuted, other.textMuted),
      success: l(success, other.success),
      onSuccess: l(onSuccess, other.onSuccess),
      warning: l(warning, other.warning),
      warningContainer: l(warningContainer, other.warningContainer),
      fieldBorder: l(fieldBorder, other.fieldBorder),
      danger: l(danger, other.danger),
      dangerContainer: l(dangerContainer, other.dangerContainer),
      qrBackground: l(qrBackground, other.qrBackground),
      qrForeground: l(qrForeground, other.qrForeground),
      bubbleOutgoingText: l(bubbleOutgoingText, other.bubbleOutgoingText),
      bubbleOutgoingMeta: l(bubbleOutgoingMeta, other.bubbleOutgoingMeta),
      bubbleIncomingMeta: l(bubbleIncomingMeta, other.bubbleIncomingMeta),
      scrim: l(scrim, other.scrim),
    );
  }
}

/// `context.sha.text` and so on: the colours of the current theme.
extension ShaColorsOf on BuildContext {
  ShaColors get sha => ShaColors.of(this);
}

abstract final class ShaFonts {
  static const sans = 'Manrope';
  static const mono = 'JetBrainsMono';
}

/// The theme of the scanner (F17): always dark, whatever the app's theme,
/// because its text lies on the camera's image and a dark veil (review of
/// #91).
ThemeData buildCameraTheme() => buildShaTheme(ShaColors.dark);

/// The app's theme with the colours [c] ([ShaColors.dark] by default).
ThemeData buildShaTheme([ShaColors c = ShaColors.dark]) {
  final scheme =
      (c.brightness == Brightness.dark
              ? const ColorScheme.dark()
              : const ColorScheme.light())
          .copyWith(
            surface: c.background,
            onSurface: c.text,
            onSurfaceVariant: c.textSecondary,
            surfaceContainerLow: c.navBar,
            surfaceContainer: c.surface,
            surfaceContainerHigh: c.surfaceHigh,
            primary: c.primary,
            onPrimary: c.onPrimary,
            primaryContainer: c.primaryContainer,
            onPrimaryContainer: c.onPrimaryContainer,
            secondaryContainer: c.primaryContainer,
            onSecondaryContainer: c.onPrimaryContainer,
            outline: c.outline,
            outlineVariant: c.divider,
            error: c.danger,
          );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: ShaFonts.sans,
    scaffoldBackgroundColor: c.background,
    extensions: [c],
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: ShaFonts.sans,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: c.text,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.navBar,
      indicatorColor: c.primaryContainer,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: ShaFonts.sans,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? c.text
              : c.textSecondary,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? c.onPrimaryContainer
              : c.textSecondary,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: ShaFonts.sans,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        foregroundColor: c.text,
        side: BorderSide(color: c.fieldBorder),
        textStyle: const TextStyle(
          fontFamily: ShaFonts.sans,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: c.textMuted),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// The colours of a contact's initials, background and text: the same in
/// every theme, so that a contact keeps its colour.
const avatarColors = [
  (Color(0xFF2B3F55), Color(0xFFD6E4F2)),
  (Color(0xFF3A3352), Color(0xFFE2DBF7)),
  (Color(0xFF234441), Color(0xFFC9EDE6)),
  (Color(0xFF4A2F3A), Color(0xFFF3D9E2)),
  (Color(0xFF33402A), Color(0xFFDCE9CF)),
  (Color(0xFF4A3A2A), Color(0xFFF0DFCB)),
  (Color(0xFF2E3A40), Color(0xFFD5E0E6)),
];
