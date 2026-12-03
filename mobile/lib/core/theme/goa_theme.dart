import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

@immutable
class GoaPalette extends ThemeExtension<GoaPalette> {
  const GoaPalette({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textSubtle,
    required this.primary,
    required this.primaryStrong,
    required this.primarySoft,
    required this.secondary,
    required this.secondarySoft,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.tabBar,
  });

  final bool isDark;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textMuted;
  final Color textSubtle;
  final Color primary;
  final Color primaryStrong;
  final Color primarySoft;
  final Color secondary;
  final Color secondarySoft;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;
  final Color tabBar;

  static const light = GoaPalette(
    isDark: false,
    background: Color(0xFFF6F4EF),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEDEAE2),
    border: Color(0xFFE3DDD2),
    borderStrong: Color(0xFFCFC7B8),
    text: Color(0xFF101218),
    textMuted: Color(0xFF5A6170),
    textSubtle: Color(0xFF8890A0),
    primary: Color(0xFF0D9488),
    primaryStrong: Color(0xFF0F766E),
    primarySoft: Color(0xFFD9F5F0),
    secondary: Color(0xFFEA580C),
    secondarySoft: Color(0xFFFFEDE2),
    success: Color(0xFF16A34A),
    successSoft: Color(0xFFDCFCE7),
    warning: Color(0xFFD97706),
    warningSoft: Color(0xFFFEF3C7),
    danger: Color(0xFFDC2626),
    dangerSoft: Color(0xFFFEE2E2),
    info: Color(0xFF2563EB),
    infoSoft: Color(0xFFDBEAFE),
    tabBar: Color(0xFFFFFFFF),
  );

  static const dark = GoaPalette(
    isDark: true,
    background: Color(0xFF07090F),
    surface: Color(0xFF101521),
    surfaceElevated: Color(0xFF171E2E),
    surfaceMuted: Color(0xFF1A2233),
    border: Color(0xFF232C3F),
    borderStrong: Color(0xFF334059),
    text: Color(0xFFF8FAFC),
    textMuted: Color(0xFF94A3B8),
    textSubtle: Color(0xFF64748B),
    primary: Color(0xFF2DD4BF),
    primaryStrong: Color(0xFF14B8A6),
    primarySoft: Color(0xFF112C2E),
    secondary: Color(0xFFFF6B35),
    secondarySoft: Color(0xFF331D15),
    success: Color(0xFF34D399),
    successSoft: Color(0xFF0F2D22),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0xFF2F230F),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0xFF33171A),
    info: Color(0xFF60A5FA),
    infoSoft: Color(0xFF14243D),
    tabBar: Color(0xFF0C1019),
  );

  LinearGradient get heroGradient => isDark
      ? const LinearGradient(
          colors: [Color(0xFF132238), Color(0xFF0E3236), Color(0xFF261922)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        )
      : const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF0D5C56), Color(0xFFEA580C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );

  LinearGradient get fabGradient => const LinearGradient(
        colors: [Color(0xFFFF7849), Color(0xFFEA580C)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  @override
  GoaPalette copyWith({bool? isDark}) => this;

  @override
  GoaPalette lerp(ThemeExtension<GoaPalette>? other, double t) {
    if (other is! GoaPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension GoaThemeContext on BuildContext {
  GoaPalette get goa =>
      Theme.of(this).extension<GoaPalette>() ?? GoaPalette.light;
}

class GoaTheme {
  GoaTheme._();

  static ThemeData buildLight() => _build(GoaPalette.light, Brightness.light);
  static ThemeData buildDark() => _build(GoaPalette.dark, Brightness.dark);

  static ThemeData _build(GoaPalette palette, Brightness brightness) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: palette.primary,
        onPrimary: palette.isDark ? const Color(0xFF042220) : Colors.white,
        primaryContainer: palette.primarySoft,
        onPrimaryContainer: palette.primaryStrong,
        secondary: palette.secondary,
        onSecondary: Colors.white,
        secondaryContainer: palette.secondarySoft,
        onSecondaryContainer: palette.secondary,
        error: palette.danger,
        onError: Colors.white,
        errorContainer: palette.dangerSoft,
        onErrorContainer: palette.danger,
        surface: palette.surface,
        onSurface: palette.text,
        onSurfaceVariant: palette.textMuted,
        outline: palette.borderStrong,
        outlineVariant: palette.border,
      ),
      extensions: [palette],
    );

    final bodyFont = GoogleFonts.plusJakartaSansTextTheme(base.textTheme);

    final textTheme = bodyFont.copyWith(
      displaySmall: GoogleFonts.outfit(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.1,
        color: palette.text,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineMedium: GoogleFonts.outfit(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: palette.text,
      ),
      titleLarge: GoogleFonts.outfit(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
        color: palette.text,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        color: palette.text,
      ),
      bodyLarge: GoogleFonts.plusJakartaSans(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: palette.text,
      ),
      bodyMedium: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        color: palette.textMuted,
      ),
      bodySmall: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: palette.textMuted,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: palette.text,
      ),
      labelSmall: GoogleFonts.plusJakartaSans(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
        color: palette.textSubtle,
      ),
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: palette.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: palette.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: palette.surface.withValues(alpha: palette.isDark ? 0.62 : 0.72),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: Colors.white.withValues(alpha: palette.isDark ? 0.08 : 0.75),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: palette.isDark ? 0.05 : 0.72),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: palette.textSubtle, fontSize: 14),
        labelStyle: TextStyle(
          color: palette.textMuted,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: palette.isDark ? 0.10 : 0.8),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: palette.isDark ? 0.10 : 0.8),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.danger, width: 1.4),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withValues(alpha: palette.isDark ? 0.07 : 0.5),
        thickness: 0.8,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }
}
