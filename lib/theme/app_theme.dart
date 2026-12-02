import 'package:flutter/material.dart';
import '../services/theme_controller.dart';

/// Tema grafico dinamico Material 3 per Channel GCC (4 palette Energia Pokémon)
class AppTheme {
  static AppThemePalette get _p => ThemeController.instance.palette;
  static bool get isLight => _p.isLight;

  // Colori dinamici legati al tema attivo
  static Color get pokemonBlue => _p.secondary;
  static Color get pokemonBlueLight => _p.primary;
  static Color get ultraBallGold => _p.primary;
  static Color get ultraBallGoldLight => _p.primaryLight;
  static Color get pokedexRed => const Color(0xFFE3350D);
  static Color get onPrimary => _p.onPrimary;

  // Colori Risultati (W / L / D) — costanti per compatibilità test e badge ad alto contrasto
  static const Color winGreen = Color(0xFF16A34A);
  static const Color winGreenLight = Color(0xFF22C55E);
  static const Color lossRed = Color(0xFFDC2626);
  static const Color lossRedLight = Color(0xFFEF4444);
  static const Color drawYellow = Color(0xFFD97706);
  static const Color drawYellowLight = Color(0xFFFBBF24);

  // Sfondi, Superfici e Testi dinamici
  static Color get darkBackground => _p.background;
  static Color get darkBackgroundDeep => _p.backgroundDeep;
  static Color get darkSurface => _p.surface;
  static Color get darkCard => _p.card;
  static Color get darkCardElevated => _p.cardElevated;
  static Color get darkBorder => _p.border;
  static Color get inputFill => _p.inputFill;
  static Color get textPrimary => _p.textPrimary;
  static Color get textSecondary => _p.textSecondary;
  static Color get textMuted => _p.textMuted;

  /// Garantisce alto contrasto per badge W/L/D su sfondo chiaro o scuro
  static Color readableBadgeColor(Color color) {
    if (isLight && color == drawYellowLight) {
      return const Color(0xFFB45309); // Amber 700 leggibile su #FFFFFF
    }
    if (isLight && color == winGreenLight) {
      return const Color(0xFF15803D); // Green 700 leggibile su #FFFFFF
    }
    if (isLight && color == lossRedLight) {
      return const Color(0xFFDC2626); // Red 600
    }
    return color;
  }

  static ThemeData get darkTheme => buildTheme(_p);

  /// Costruisce il ThemeData Material 3 completo per la palette selezionata
  static ThemeData buildTheme(AppThemePalette p) {
    final base = p.isLight
        ? ThemeData.light(useMaterial3: true)
        : ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: p.background,
      colorScheme: ColorScheme(
        brightness: p.brightness,
        primary: p.primary,
        onPrimary: p.onPrimary,
        secondary: p.secondary,
        onSecondary: Colors.white,
        error: lossRedLight,
        onError: Colors.white,
        surface: p.surface,
        onSurface: p.textPrimary,
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: p.isLight ? 1.5 : 3,
        shadowColor: Colors.black.withValues(alpha: p.isLight ? 0.06 : 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border, width: 1.2),
        ),
        margin: const EdgeInsets.symmetric(vertical: 6),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.isLight ? p.surface : Colors.transparent,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: p.textPrimary,
          letterSpacing: 0.2,
        ),
      ),
      dividerColor: p.border,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.inputFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(color: p.textMuted, fontSize: 13),
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lossRedLight),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          elevation: p.isLight ? 1 : 3,
          shadowColor: p.primary.withValues(alpha: 0.3),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.3,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.cardElevated,
        selectedColor: p.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: p.border),
        ),
        labelStyle: TextStyle(color: p.textPrimary, fontSize: 12),
      ),
    );
  }
}
