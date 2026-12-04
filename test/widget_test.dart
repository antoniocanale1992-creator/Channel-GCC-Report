import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pokemon_gcc_tracker/main.dart';
import 'package:pokemon_gcc_tracker/models/match_round.dart';
import 'package:pokemon_gcc_tracker/models/tournament_report.dart';
import 'package:pokemon_gcc_tracker/services/theme_controller.dart';
import 'package:pokemon_gcc_tracker/services/tournament_coach_service.dart';
import 'package:pokemon_gcc_tracker/widgets/deck_icons_row.dart';
import 'package:pokemon_gcc_tracker/widgets/monthly_stats_card.dart';
import 'package:pokemon_gcc_tracker/widgets/sprite_image.dart';
import 'package:pokemon_gcc_tracker/widgets/tournament_ai_coach_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('it_IT', null);
    await ThemeController.instance.setTheme(ThemeController.limitlessLightId);
    TournamentCoachService.instance.resetStateForTest();
  });

  testWidgets('Verifica che AuthGate mostri la schermata di login Google se non autenticato',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PokemonGccTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Channel GCC'), findsOneWidget);
    expect(find.text('Accedi con Google'), findsOneWidget);
  });

  test('Verifica ThemeController cambio tra i 4 temi e persistenza locale', () async {
    expect(ThemeController.availableThemes.length, 4);
    expect(ThemeController.instance.currentThemeId, ThemeController.limitlessLightId);
    expect(ThemeController.instance.palette.isLight, true);

    await ThemeController.instance.setTheme(ThemeController.fuocoDarkId);
    expect(ThemeController.instance.currentThemeId, ThemeController.fuocoDarkId);
    expect(ThemeController.instance.palette.isLight, false);

    await ThemeController.instance.setTheme(ThemeController.psicoDarkId);
    expect(ThemeController.instance.currentThemeId, ThemeController.psicoDarkId);

    await ThemeController.instance.setTheme(ThemeController.erbaDarkId);
    expect(ThemeController.instance.currentThemeId, ThemeController.erbaDarkId);

    // Verifica ripristino da SharedPreferences
    await ThemeController.instance.applyRemoteTheme(ThemeController.limitlessLightId);
    expect(ThemeController.instance.currentThemeId, ThemeController.limitlessLightId);
  });

  testWidgets('Verifica MonthlyStatsCard filtraggio mensile e cambio mese',
      (WidgetTester tester) async {
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1, 15);
    final reports = [
      TournamentReport(
        id: 'r1',
        eventDate: DateTime(now.year, now.month, 5),
        eventType: 'League Challenge',
        deckUsed: 'Dragapult ex',
        roundsCount: 3,
        rounds: [
          MatchRound(roundNumber: 1, outcome: MatchOutcome.win),
          MatchRound(roundNumber: 2, outcome: MatchOutcome.win),
          MatchRound(roundNumber: 3, outcome: MatchOutcome.loss),
        ],
      ),
      TournamentReport(
        id: 'r2',
        eventDate: prevMonth,
        eventType: 'League Cup',
        deckUsed: 'Charizard ex',
        roundsCount: 4,
        rounds: [
          MatchRound(roundNumber: 1, outcome: MatchOutcome.win),
          MatchRound(roundNumber: 2, outcome: MatchOutcome.win),
          MatchRound(roundNumber: 3, outcome: MatchOutcome.win),
          MatchRound(roundNumber: 4, outcome: MatchOutcome.win),
        ],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonthlyStatsCard(reports: reports),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Statistiche Mensili'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2-1-0'), findsOneWidget);
    expect(find.text('67%'), findsOneWidget);
    expect(find.text('Dragapult ex'), findsOneWidget);

    // Naviga al mese precedente
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();

    expect(find.text('4-0-0'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Charizard ex'), findsOneWidget);
  });

  testWidgets('Verifica TournamentAiCoachSection badge quota, consigli, follow-up e stato limite',
      (WidgetTester tester) async {
    final reportEmpty = TournamentReport(
      id: 'ai_w1',
      eventDate: DateTime(2026, 12, 4),
      eventType: 'Local',
      deckUsed: 'Dragapult ex',
      roundsCount: 1,
      rounds: [MatchRound(roundNumber: 1, outcome: MatchOutcome.win)],
      toImprove: 'Partenze lente',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentAiCoachSection(report: reportEmpty),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10 consigli rimasti oggi (0/10 usati)'), findsOneWidget);
    expect(find.text('Genera Consigli AI'), findsOneWidget);
    expect(find.text('Chiedi un chiarimento sul mazzo...'), findsOneWidget);

    // Simula utente con 3 analisi già effettuate oggi (passa subito a 7 rimaste su 10)
    TournamentCoachService.instance.quotaNotifier.value = const AiQuotaStatus(
      userUsed: 3,
      userLimit: 10,
      globalUsed: 3,
      globalLimit: 250,
    );
    await tester.pumpAndSettle();

    expect(find.text('7 consigli rimasti oggi (3/10 usati)'), findsOneWidget);
    final followUpField = tester.widget<TextField>(find.byType(TextField));
    expect(followUpField.enabled, true);
    final sendBtn = tester.widget<IconButton>(find.byType(IconButton));
    expect(sendBtn.onPressed, isNotNull);

    final reportWithAdvice = reportEmpty.copyWith(
      aiAdvice: '- **Criticità emerse**: Poche energie in early.\n- **Cambi lista OUT/IN**: -1 Switch +1 Crispín',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentAiCoachSection(report: reportWithAdvice),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rigenera'), findsOneWidget);
    expect(find.text('Chiedi un chiarimento sul mazzo...'), findsOneWidget);

    // Simula esaurimento quota giornaliera (10/10 usate)
    TournamentCoachService.instance.quotaNotifier.value = const AiQuotaStatus(
      userUsed: 10,
      userLimit: 10,
      globalUsed: 25,
      globalLimit: 250,
    );
    await tester.pumpAndSettle();

    expect(find.text('Limite gratuito giornaliero raggiunto'), findsOneWidget);
    expect(find.text('Limite raggiunto'), findsOneWidget);
    final disabledField = tester.widget<TextField>(find.byType(TextField));
    expect(disabledField.enabled, false);
    final disabledSend = tester.widget<IconButton>(find.byType(IconButton));
    expect(disabledSend.onPressed, isNull);
  });

  testWidgets('Verifica DeckIconsRow con 0, 1 e 2 miniature trasparenti',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DeckIconsRow(iconUrls: []),
              DeckIconsRow(iconUrls: ['https://r2.limitlesstcg.net/pokemon/gen9/dragapult.png']),
              DeckIconsRow(
                iconUrls: [
                  'https://r2.limitlesstcg.net/pokemon/gen9/dragapult.png',
                  'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/iron-ball.png',
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DeckIconsRow), findsNWidgets(3));
    expect(find.byType(LimitlessSpriteImage), findsNWidgets(3));
    expect(find.byIcon(Icons.catching_pokemon), findsAtLeastNWidgets(1));
  });

  testWidgets('Verifica renderizzazione completa di tutte le sezioni del report torneo',
      (WidgetTester tester) async {
    // Imposta una dimensione tipica di smartphone moderno
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    // Carica l'applicazione simulando utente autenticato per testare le schermate interne
    await tester.pumpWidget(const PokemonGccTrackerApp(bypassAuthForTest: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Verifica schermata iniziale: Storico Tornei con titolo Channel GCC
    expect(find.text('Channel GCC'), findsOneWidget);
    expect(find.text('Chiaro'), findsOneWidget);

    // Verifica presenza della barra azioni rapide Mazzi e Location
    expect(find.text('Mazzi'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);

    // Verifica presenza del tasto Esporta Dati nell'AppBar
    expect(find.byTooltip('Esporta Dati'), findsOneWidget);

    // Verifica link Privacy Policy & Note Legali Store
    expect(find.text('Privacy Policy & Note Legali Store'), findsOneWidget);

    // Tocca il pulsante '+' in alto a destra per creare un nuovo report
    await tester.tap(find.byTooltip('Nuovo Report'));
    await tester.pumpAndSettle();

    // 1. Verifica Sezione Info Torneo
    expect(find.text('Info Torneo'), findsOneWidget);
    expect(find.text("Data dell'evento"), findsOneWidget);
    expect(find.text('Tipo di Evento'), findsOneWidget);
    expect(find.text('Location (Fumetteria / Negozio)'), findsOneWidget);
    expect(find.text('Mazzo Utilizzato'), findsOneWidget);

    // 2. Verifica Sezione Selezione Turni
    expect(find.text('Numero di Turni (Svizzera)'), findsOneWidget);

    // 3. Verifica Sezione Dinamica Match (default 3 turni)
    expect(find.text('Turno 1'), findsOneWidget);
    expect(find.text('Turno 2'), findsOneWidget);
    expect(find.text('Turno 3'), findsOneWidget);
    expect(find.text('vs'), findsNWidgets(3));
    expect(find.text('Risultato'), findsNWidgets(3));
    expect(find.text('W'), findsNWidgets(3));
    expect(find.text('L'), findsNWidgets(3));
    expect(find.text('D'), findsNWidgets(3));
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsNWidgets(3));

    // 4. Verifica Sezione Statistica Finale
    expect(find.text('Statistica Finale'), findsOneWidget);
    expect(find.text('Score Finale (W - L - D)'), findsOneWidget);
    expect(find.text('Numero di Partecipanti'), findsOneWidget);
    expect(find.text('Posizione Finale'), findsOneWidget);
    expect(find.text('Punti Ottenuti (CP / Punti Fumetteria)'), findsOneWidget);

    // 5. Verifica Sezione Retrospettiva
    expect(find.text('Ha funzionato'), findsOneWidget);
    expect(find.text('Da migliorare'), findsOneWidget);

    // 6. Verifica Footer
    expect(find.text('Powered By Antonio Canale - BETA'), findsOneWidget);

    // 6. Verifica Pulsante Salva Report Torneo
    expect(find.text('Salva Report Torneo'), findsOneWidget);

    // Test interazione con chip [W] del Turno 1
    final firstWChip = find.text('W').first;
    await tester.ensureVisible(firstWChip);
    await tester.pumpAndSettle();
    await tester.tap(firstWChip);
    await tester.pumpAndSettle();

    // Lo score automatico riflette la vittoria
    expect(find.text('1 W'), findsOneWidget);
    expect(find.text('0 L'), findsOneWidget);
    expect(find.text('0 D'), findsOneWidget);
    expect(find.text('Win Rate: 100%'), findsOneWidget);
  });
}
