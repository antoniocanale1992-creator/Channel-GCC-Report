import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Dialog completo per Informativa sulla Privacy, Conformità Store e Disclaimer Pokémon
class PrivacyPolicyDialog extends StatelessWidget {
  const PrivacyPolicyDialog({super.key});

  static void show(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => const PrivacyPolicyDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppTheme.darkBorder, width: 1.2),
      ),
      title: Row(
        children: [
          Icon(Icons.policy_outlined, color: AppTheme.ultraBallGold, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Privacy & Note Legali',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Disclaimer Pokémon
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.ultraBallGold.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.ultraBallGold.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AVVISO SUI MARCHI REGISTRATI',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ultraBallGold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pokémon e Pokémon Gioco di Carte Collezionabili (GCC/TCG) sono marchi di Nintendo, Creatures Inc. e Game Freak Inc.\n'
                      'Channel GCC è un\'applicazione amatoriale indipendente senza fini commerciali, non affiliata, autorizzata o sponsorizzata da The Pokémon Company o Nintendo.',
                      style: TextStyle(fontSize: 12, color: AppTheme.textPrimary, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              _buildSectionTitle('1. Tipologia di Dati Trattati'),
              _buildSectionBody(
                'L\'applicazione memorizza unicamente i dati inseriti volontariamente dall\'utente: '
                'report delle partite dei tornei, considerazioni e impressioni tattiche per ciascun turno, '
                'esiti dei match (W/L/D), liste mazzi, note strategiche e location/fumetterie.',
              ),

              _buildSectionTitle('2. Permessi, PWA & Tracciamento'),
              _buildSectionBody(
                '• NESSUN tracciamento pubblicitario, cookie di terze parti o profilazione.\n'
                '• NESSUN accesso a contatti, galleria, microfono o fotocamera.\n'
                '• L\'avvio del navigatore per le fumetterie utilizza Google Maps solo su esplicita richiesta dell\'utente.',
              ),

              _buildSectionTitle('3. Cloud Firestore & Analisi AI Opzionale'),
              _buildSectionBody(
                'I dati risiedono in locale sul dispositivo con architettura Offline-First. In caso di accesso autenticato, '
                'i dati vengono sincronizzati in Cloud Firestore isolati per utente (users/{userId}/**). '
                'Solo su esplicito tocco del pulsante "Genera Consigli AI", i dettagli del torneo selezionato (lista mazzo, matchup e note) '
                'vengono inviati a Google Gemini 2.5 Flash per generare suggerimenti tecnici salvati poi nel report. '
                'Il Kill Switch remoto verifica unicamente lo stato di servizio (config/app_status) senza raccogliere dati personali.',
              ),

              _buildSectionTitle('4. Diritti dell\'Utente (GDPR / CCPA / Store Policy)'),
              _buildSectionBody(
                '• Portabilità (Art. 20 GDPR): Puoi esportare tutti i tuoi dati in qualsiasi momento in formato JSON strutturato o riepilogo testuale.\n'
                '• Diritto all\'Oblio e Cancellazione Totale (Art. 17 GDPR): Dalla sezione Account puoi eliminare definitivamente '
                'e in modo irreversibile sia l\'account autenticato che tutti i record locali e cloud con un solo tocco.',
              ),

              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Sviluppato da Antonio Canale\nVersione 1.5.0 (PWA & Cloud) - Channel GCC',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.ultraBallGold,
            foregroundColor: AppTheme.onPrimary,
          ),
          onPressed: () => Navigator.pop(context),
          child: const Text('Ho Capito'),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 10.0, bottom: 4.0),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: AppTheme.ultraBallGold,
        ),
      ),
    );
  }

  Widget _buildSectionBody(String body) {
    return Text(
      body,
      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.35),
    );
  }
}
