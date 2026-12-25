import 'package:material_ui/material_ui.dart';

/// Exact design tokens extracted from the ChaloGo Figma file (`hVv0c3P0uMQ8pzOTZd3T3W`).
class AppTheme {
  // Brand & Core Colors
  static const Color primaryGreen = Color(0xFF15352B); // Dark forest green (Welcome, Hero, active chips)
  static const Color lime = Color(0xFFDDF593); // Electric lime accent (CTAs, active nav pill, wordmark badge)
  static const Color textDark = Color(0xFF152C24); // Deep heading & primary ink
  static const Color textMuted = Color(0xFF52655D); // Secondary labels & subtitles
  static const Color heroSubtext = Color(0xFFBFD4C8); // Muted mint text on dark green hero

  // Surfaces & Borders
  static const Color surfaceBg = Color(0xFFF6F8F1); // Warm organic canvas background
  static const Color softGreen = Color(0xFFE8F0E6); // Back badges, info notes, soft tiles
  static const Color sageOlive = Color(0xFFEDF1DF); // Deliver parcel tile background
  static const Color cardBorder = Color(0xFFDCE5D9); // Subtle 1px card & input outline

  // Status Colors
  static const Color emerald = Color(0xFF1E6F50);
  static const Color saffron = Color(0xFFC26A00);
  static const Color warningBg = Color(0xFFFDF0D5);
  static const Color warningText = Color(0xFF8A5300);
  static const Color softSaffron = Color(0xFFFDF0D5);
  static const Color danger = Color(0xFFB42318);

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryGreen,
      primary: primaryGreen,
      secondary: lime,
      surface: Colors.white,
      error: danger,
    ),
    scaffoldBackgroundColor: surfaceBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: surfaceBg,
      foregroundColor: textDark,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: textDark,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: cardBorder),
      ),
      margin: const EdgeInsets.symmetric(vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: const TextStyle(color: textMuted, fontSize: 12, fontWeight: FontWeight.w600),
      hintStyle: const TextStyle(color: textMuted, fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: primaryGreen, width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: lime,
        foregroundColor: textDark,
        elevation: 0,
        minimumSize: const Size(double.infinity, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: textDark,
        backgroundColor: Colors.white,
        side: const BorderSide(color: cardBorder, width: 1.2),
        minimumSize: const Size(double.infinity, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
