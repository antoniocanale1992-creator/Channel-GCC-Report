import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'screens/auth_gate.dart';
import 'screens/maintenance_screen.dart';
import 'services/auth_service.dart';
import 'services/kill_switch_service.dart';
import 'services/sync_service.dart';
import 'services/theme_controller.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await SyncService.instance.enableOfflinePersistence();
  } catch (e) {
    debugPrint('Firebase init: $e');
  }

  // Inizializza tema salvato, Kill Switch remoto e autenticazione
  await ThemeController.instance.init();
  await KillSwitchService.instance.checkAppStatus();
  await AuthService.instance.init();

  runApp(const PokemonGccTrackerApp());
}

/// Applicazione per la gestione e il tracciamento dei tornei Local di Pokémon GCC (PWA & Mobile)
class PokemonGccTrackerApp extends StatefulWidget {
  final bool bypassAuthForTest;

  const PokemonGccTrackerApp({super.key, this.bypassAuthForTest = false});

  @override
  State<PokemonGccTrackerApp> createState() => _PokemonGccTrackerAppState();
}

class _PokemonGccTrackerAppState extends State<PokemonGccTrackerApp> {
  @override
  void initState() {
    super.initState();
    KillSwitchService.instance.statusNotifier.addListener(_onStatusChanged);
  }

  @override
  void dispose() {
    KillSwitchService.instance.statusNotifier.removeListener(_onStatusChanged);
    super.dispose();
  }

  void _onStatusChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final killStatus = KillSwitchService.instance.currentStatus;

    return ValueListenableBuilder<AppThemePalette>(
      valueListenable: ThemeController.instance.paletteNotifier,
      builder: (context, palette, _) {
        return MaterialApp(
          title: 'Channel GCC',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildTheme(palette),
          // Supporto localizzazione in lingua italiana per calendari, datepicker e formati
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('it', 'IT'),
            Locale('en', 'US'),
          ],
          locale: const Locale('it', 'IT'),
          home: killStatus.isActive
              ? AuthGate(bypassAuthForTest: widget.bypassAuthForTest)
              : MaintenanceScreen(
                  message: killStatus.maintenanceMessage,
                  onRetry: () => setState(() {}),
                ),
        );
      },
    );
  }
}
