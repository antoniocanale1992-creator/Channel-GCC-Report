import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

/// Definizione completa di una palette tema per Channel GCC
class AppThemePalette {
  final String id;
  final String name;
  final String shortName;
  final Brightness brightness;
  final Color background;
  final Color backgroundDeep;
  final Color surface;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color inputFill;
  final Color primary;
  final Color primaryLight;
  final Color secondary;
  final Color onPrimary;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color dotColor;

  const AppThemePalette({
    required this.id,
    required this.name,
    required this.shortName,
    required this.brightness,
    required this.background,
    required this.backgroundDeep,
    required this.surface,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.inputFill,
    required this.primary,
    required this.primaryLight,
    required this.secondary,
    required this.onPrimary,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.dotColor,
  });

  bool get isLight => brightness == Brightness.light;
}

/// Controller globale per la gestione dei 4 temi Material 3 di Channel GCC
/// con persistenza automatica su SharedPreferences e Cloud Firestore (users/{userId}).
class ThemeController {
  static const String _themePrefsKey = 'channel_gcc_theme_id';

  static const String limitlessLightId = 'limitless_light';
  static const String fuocoDarkId = 'fuoco_dark';
  static const String psicoDarkId = 'psico_dark';
  static const String erbaDarkId = 'erba_dark';

  static ThemeController? _instance;
  ThemeController._();
  static ThemeController get instance => _instance ??= ThemeController._();

  static const AppThemePalette limitlessLight = AppThemePalette(
    id: limitlessLightId,
    name: 'Limitless Chiaro',
    shortName: 'Chiaro',
    brightness: Brightness.light,
    background: Color(0xFFF8FAFC),
    backgroundDeep: Color(0xFFF1F5F9),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardElevated: Color(0xFFF1F5F9),
    border: Color(0xFFE2E8F0),
    inputFill: Color(0xFFF1F5F9),
    primary: Color(0xFFE3350D), // Rosso Pokéball
    primaryLight: Color(0xFFE3350D),
    secondary: Color(0xFF2563EB), // Blu Limitless
    onPrimary: Colors.white,
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    dotColor: Color(0xFFE3350D),
  );

  static const AppThemePalette fuocoDark = AppThemePalette(
    id: fuocoDarkId,
    name: 'Fuoco (Dark)',
    shortName: 'Fuoco',
    brightness: Brightness.dark,
    background: Color(0xFF121214),
    backgroundDeep: Color(0xFF0B0B0D),
    surface: Color(0xFF1C1C21),
    card: Color(0xFF1C1C21),
    cardElevated: Color(0xFF25252C),
    border: Color(0xFF2E2E36),
    inputFill: Color(0xFF0D0D10),
    primary: Color(0xFFF97316), // Arancione
    primaryLight: Color(0xFFFBBF24), // Ambra
    secondary: Color(0xFFFBBF24),
    onPrimary: Color(0xFF0F172A),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFA1A1AA),
    textMuted: Color(0xFF71717A),
    dotColor: Color(0xFFF97316),
  );

  static const AppThemePalette psicoDark = AppThemePalette(
    id: psicoDarkId,
    name: 'Psico (Dark)',
    shortName: 'Psico',
    brightness: Brightness.dark,
    background: Color(0xFF131118),
    backgroundDeep: Color(0xFF0B0A0F),
    surface: Color(0xFF1E1A26),
    card: Color(0xFF1E1A26),
    cardElevated: Color(0xFF282233),
    border: Color(0xFF312B3D),
    inputFill: Color(0xFF0D0B12),
    primary: Color(0xFFD946EF), // Magenta
    primaryLight: Color(0xFFE879F9),
    secondary: Color(0xFF10B981), // Smeraldo
    onPrimary: Colors.white,
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFA79EB8),
    textMuted: Color(0xFF786F8A),
    dotColor: Color(0xFFD946EF),
  );

  static const AppThemePalette erbaDark = AppThemePalette(
    id: erbaDarkId,
    name: 'Erba (Dark)',
    shortName: 'Erba',
    brightness: Brightness.dark,
    background: Color(0xFF0F1512),
    backgroundDeep: Color(0xFF090D0B),
    surface: Color(0xFF18221D),
    card: Color(0xFF18221D),
    cardElevated: Color(0xFF202D27),
    border: Color(0xFF27362F),
    inputFill: Color(0xFF0A0F0C),
    primary: Color(0xFF22C55E), // Verde
    primaryLight: Color(0xFF84CC16), // Lime
    secondary: Color(0xFF84CC16),
    onPrimary: Color(0xFF0F172A),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A89C),
    textMuted: Color(0xFF647A6E),
    dotColor: Color(0xFF22C55E),
  );

  static const List<AppThemePalette> availableThemes = [
    limitlessLight,
    fuocoDark,
    psicoDark,
    erbaDark,
  ];

  final ValueNotifier<AppThemePalette> paletteNotifier =
      ValueNotifier<AppThemePalette>(limitlessLight);

  AppThemePalette get palette => paletteNotifier.value;
  String get currentThemeId => palette.id;

  AppThemePalette paletteById(String? id) {
    for (final p in availableThemes) {
      if (p.id == id) return p;
    }
    return limitlessLight;
  }

  /// Inizializza il tema dalle preferenze locali
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(_themePrefsKey);
      if (savedId != null && savedId.isNotEmpty) {
        paletteNotifier.value = paletteById(savedId);
      }
    } catch (_) {}
  }

  /// Applica il tema ricevuto da Firestore senza ri-scrivere su Firestore
  Future<void> applyRemoteTheme(String? themeId) async {
    if (themeId == null || themeId.isEmpty) return;
    final resolved = paletteById(themeId);
    if (resolved.id == paletteNotifier.value.id) return;
    paletteNotifier.value = resolved;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themePrefsKey, resolved.id);
    } catch (_) {}
  }

  /// Cambia tema istantaneamente e salva in SharedPreferences + Cloud Firestore
  Future<void> setTheme(String themeId) async {
    final resolved = paletteById(themeId);
    paletteNotifier.value = resolved;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themePrefsKey, resolved.id);
    } catch (_) {}

    _saveThemeToFirestore(resolved.id);
  }

  void _saveThemeToFirestore(String themeId) {
    try {
      if (Firebase.apps.isEmpty) return;
      final uid = AuthService.instance.currentUid;
      if (uid == null || uid.isEmpty) return;

      FirebaseFirestore.instance.collection('users').doc(uid).set({
        'themeId': themeId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).catchError((e) {
        debugPrint('Firestore theme save error: $e');
      });
    } catch (e) {
      debugPrint('Theme Firestore sync skipped: $e');
    }
  }
}
