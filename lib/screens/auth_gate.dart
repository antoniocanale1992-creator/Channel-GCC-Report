import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pokemon_tcg_badge.dart';
import '../widgets/privacy_policy_dialog.dart';
import '../widgets/tcg_playmat_background.dart';
import 'tournament_history_screen.dart';

/// Auth Gate basato su FirebaseAuth.instance.authStateChanges():
/// richiede l'autenticazione con Google prima di accedere a qualsiasi schermata dell'app.
class AuthGate extends StatefulWidget {
  final bool bypassAuthForTest;

  const AuthGate({super.key, this.bypassAuthForTest = false});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _lastSyncedUid;

  void _ensureUserSynced(User user) {
    if (_lastSyncedUid == user.uid) return;
    _lastSyncedUid = user.uid;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await AuthService.instance.syncFromFirebaseUser(user);
      await SyncService.instance.startRealtimeSync(user.uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bypassAuthForTest) {
      return const TournamentHistoryScreen();
    }

    final hasFirebase = Firebase.apps.isNotEmpty;
    if (!hasFirebase) {
      return const GoogleLoginScreen();
    }

    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: AppTheme.darkBackground,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PokemonTcgBadge(size: 64),
                  SizedBox(height: 20),
                  CircularProgressIndicator(color: AppTheme.ultraBallGold),
                  SizedBox(height: 12),
                  Text(
                    'Verifica sessione in corso...',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                  ),
                ],
              ),
            ),
          );
        }

        final user = snapshot.data;
        if (user != null && !user.isAnonymous) {
          _ensureUserSynced(user);
          return const TournamentHistoryScreen();
        }

        _lastSyncedUid = null;
        return const GoogleLoginScreen();
      },
    );
  }
}

/// Schermata di benvenuto con Accesso Obbligatorio tramite Google
class GoogleLoginScreen extends StatefulWidget {
  const GoogleLoginScreen({super.key});

  @override
  State<GoogleLoginScreen> createState() => _GoogleLoginScreenState();
}

class _GoogleLoginScreenState extends State<GoogleLoginScreen> {
  bool _isLoading = false;
  String? _errorMessage;

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final profile = await AuthService.instance.loginWithGoogleNative();
      if (profile == null && mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Accesso annullato. Effettua il login con Google per continuare.';
        });
      }
      // Se profile != null, FirebaseAuth.authStateChanges() emetterà il nuovo User automaticamente
    } catch (e) {
      if (!mounted) return;
      String msg = 'Impossibile completare l\'accesso con Google. Riprova.';
      final raw = e.toString().toLowerCase();
      if (raw.contains('popup-blocked') || raw.contains('popup_blocked')) {
        msg = 'Il browser ha bloccato il pop-up di accesso Google. Consenti i pop-up e riprova.';
      } else if (raw.contains('popup-closed-by-user') || raw.contains('cancelled')) {
        msg = 'Finestra di accesso chiusa prima del completamento.';
      } else if (raw.contains('network')) {
        msg = 'Errore di rete. Controlla la connessione Internet e riprova.';
      }
      setState(() {
        _isLoading = false;
        _errorMessage = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TcgPlaymatBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const PokemonTcgBadge(size: 78),
                    const SizedBox(height: 18),
                    const Text(
                      'Channel GCC Report',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textPrimary,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.ultraBallGold.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppTheme.ultraBallGold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Text(
                        'Pokémon TCG Local Tracker',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.ultraBallGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Accedi per iniziare',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Collega il tuo account Google per salvare in sicurezza tornei, mazzi, miniature e considerazioni su tutti i tuoi dispositivi.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSecondary,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 18),

                            _buildFeatureRow(
                              Icons.auto_awesome_rounded,
                              'Miniature automatiche da liste Limitless & TCGdex',
                            ),
                            const SizedBox(height: 10),
                            _buildFeatureRow(
                              Icons.cloud_done_rounded,
                              'Sincronizzazione istantanea con supporto offline',
                            ),
                            const SizedBox(height: 10),
                            _buildFeatureRow(
                              Icons.lock_outline_rounded,
                              'Archivio privato isolato per singolo account Google',
                            ),
                            const SizedBox(height: 22),

                            if (_errorMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: AppTheme.lossRed.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppTheme.lossRedLight.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppTheme.lossRedLight,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],

                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF0F172A),
                                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 4,
                              ),
                              onPressed: _isLoading ? null : _signInWithGoogle,
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Color(0xFF0F172A),
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 22,
                                          height: 22,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Color(0xFFEA4335),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Text(
                                            'G',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        const Text(
                                          'Accedi con Google',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    const Text(
                      'Powered By Antonio Canale - BETA',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () => PrivacyPolicyDialog.show(context),
                      borderRadius: BorderRadius.circular(6),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text(
                          'Privacy Policy & Note Legali Store',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(IconData icon, String text) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppTheme.ultraBallGold.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: AppTheme.ultraBallGold),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
