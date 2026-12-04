import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pokemon_gcc_tracker/models/deck_model.dart';
import 'package:pokemon_gcc_tracker/models/match_round.dart';
import 'package:pokemon_gcc_tracker/models/tournament_report.dart';
import 'package:pokemon_gcc_tracker/services/storage_service.dart';
import 'package:pokemon_gcc_tracker/services/tournament_coach_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('it_IT', null);
    TournamentCoachService.instance.resetStateForTest();
  });

  TournamentReport sampleReport({String aiAdvice = ''}) {
    return TournamentReport(
      id: 'rep_ai_1',
      eventDate: DateTime(2026, 12, 4),
      eventType: 'League Challenge',
      location: 'Fumetteria Il Covo',
      deckUsed: 'Dragapult ex',
      roundsCount: 2,
      rounds: [
        MatchRound(
          roundNumber: 1,
          opponentDeck: 'Charizard ex',
          outcome: MatchOutcome.win,
          considerations: 'Phantom Dive perfetto sui Charmander.',
        ),
        MatchRound(
          roundNumber: 2,
          opponentDeck: 'Raging Bolt ex',
          outcome: MatchOutcome.loss,
          considerations: 'Troppo lento in T1 senza Buddy-Buddy Poffin.',
        ),
      ],
      whatWorked: 'Ottima stabilità in mid-game con Drakloak.',
      toImprove: 'Aggiungere consistenza per i primi turni.',
      aiAdvice: aiAdvice,
    );
  }

  test('TournamentReport serializza e deserializza aiAdvice', () {
    final rep = sampleReport(aiAdvice: '- **Criticità emerse**: Start lento.');
    final json = rep.toJson();
    final restored = TournamentReport.fromJson(json);

    expect(restored.aiAdvice, '- **Criticità emerse**: Start lento.');
  });

  test('buildAnalysisPrompt include lista mazzo completa, matchup, note e Da migliorare', () {
    final deck = DeckModel(
      id: 'd1',
      name: 'Dragapult ex',
      decklist: '4 Dreepy TWM 128\n4 Dragapult ex TWM 130\n4 Buddy-Buddy Poffin TEF 144',
    );
    final prompt = TournamentCoachService.instance.buildAnalysisPrompt(
      report: sampleReport(),
      matchingDeck: deck,
    );

    expect(prompt, contains('Dragapult ex'));
    expect(prompt, contains('4 Dragapult ex TWM 130'));
    expect(prompt, contains('Turno 1: vs Charizard ex -> Vittoria (W) | Note: Phantom Dive perfetto sui Charmander.'));
    expect(prompt, contains('Turno 2: vs Raging Bolt ex -> Sconfitta (L) | Note: Troppo lento in T1 senza Buddy-Buddy Poffin.'));
    expect(prompt, contains('Ha funzionato: Ottima stabilità in mid-game con Drakloak.'));
    expect(prompt, contains('Da migliorare: Aggiungere consistenza per i primi turni.'));
    expect(prompt, contains('Criticità emerse'));
    expect(prompt, contains('Cambi lista OUT/IN'));
    expect(prompt, contains('Piano matchup'));
  });

  test('Gemini 2.5 Flash config rigida, cooldown 15s, limite 10/giorno utente (da 3 a 7 rimaste) e persistenza aiAdvice', () async {
    var currentNow = DateTime(2026, 12, 4, 10, 0, 0);
    int callCount = 0;

    final mockClient = MockClient((request) async {
      callCount++;
      expect(request.url.path, '/v1beta/models/gemini-2.5-flash:generateContent');
      final reqJson = jsonDecode(request.body) as Map<String, dynamic>;
      final genCfg = reqJson['generationConfig'] as Map<String, dynamic>;
      expect(genCfg['maxOutputTokens'], 350);
      expect(genCfg['temperature'], 0.4);
      expect(genCfg['thinkingConfig'], {'thinkingBudget': 0});

      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '- **Criticità emerse**: Start lento #$callCount'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final coach = TournamentCoachService.instance;
    coach.configureForTest(
      httpClient: mockClient,
      nowProvider: () => currentNow,
      apiKeyOverride: 'TEST_MANAGED_GEMINI_KEY',
    );

    expect(TournamentCoachService.dailyUserLimit, 10);
    expect(TournamentCoachService.dailyGlobalLimit, 250);

    // Simula utente che aveva già effettuato 3 chiamate oggi con il vecchio limite
    final dateKey = coach.todayDateKey();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('channel_gcc_ai_user_usage_$dateKey', 3);
    await prefs.setInt('channel_gcc_ai_global_usage_$dateKey', 3);
    final initialStatus = await coach.refreshQuota();
    expect(initialStatus.userUsed, 3);
    expect(initialStatus.userLimit, 10);
    expect(initialStatus.remainingUser, 7);
    expect(initialStatus.isDailyLimitReached, false);

    final report = sampleReport();
    await StorageService.instance.saveReport(report);

    // 4a chiamata della giornata (1a in sessione) -> successo & passa a 4/10 (6 rimaste)
    final r1 = await coach.generateAdvice(report: report);
    expect(r1.success, true);
    expect(callCount, 1);
    expect(coach.quotaNotifier.value.userUsed, 4);
    expect(coach.quotaNotifier.value.remainingUser, 6);
    final savedReports = await StorageService.instance.getReports();
    expect(savedReports.first.aiAdvice, contains('Start lento #1'));

    // Chiamata immediata dentro cooldown 15s -> bloccata senza HTTP e senza scalare quota
    currentNow = currentNow.add(const Duration(seconds: 5));
    final rCooldown = await coach.generateAdvice(report: savedReports.first);
    expect(rCooldown.success, false);
    expect(rCooldown.cooldownSeconds, greaterThan(0));
    expect(callCount, 1);
    expect(coach.quotaNotifier.value.remainingUser, 6);

    // 5a chiamata della giornata (follow-up) dopo 16s -> successo (5/10, 5 rimaste)
    currentNow = currentNow.add(const Duration(seconds: 12));
    final r2 = await coach.askFollowUp(
      report: savedReports.first,
      question: 'Quanti Poffin gioco?',
    );
    expect(r2.success, true);
    expect(r2.advice, contains('Chiarimento (Quanti Poffin gioco?)'));
    expect(callCount, 2);
    expect(coach.quotaNotifier.value.userUsed, 5);
    expect(coach.quotaNotifier.value.remainingUser, 5);

    // Porta l'utente a 9/10 e verifica la 10a chiamata + blocco all'11a
    await prefs.setInt('channel_gcc_ai_user_usage_$dateKey', 9);
    currentNow = currentNow.add(const Duration(seconds: 16));
    final rLast = await coach.generateAdvice(report: savedReports.first);
    expect(rLast.success, true);
    expect(callCount, 3);
    expect(coach.quotaNotifier.value.userUsed, 10);
    expect(coach.quotaNotifier.value.remainingUser, 0);
    expect(coach.quotaNotifier.value.isDailyLimitReached, true);

    // 11a chiamata -> bloccata per limite giornaliero utente 10/10
    currentNow = currentNow.add(const Duration(seconds: 20));
    final rBlocked = await coach.generateAdvice(report: savedReports.first);
    expect(rBlocked.success, false);
    expect(rBlocked.errorMessage, contains('Limite gratuito giornaliero raggiunto'));
    expect(callCount, 3);
  });

  test('Gestione pulita HTTP 429 / RESOURCE_EXHAUSTED senza retry automatici', () async {
    int callCount = 0;
    final mockClient = MockClient((request) async {
      callCount++;
      return http.Response(
        jsonEncode({
          'error': {
            'code': 429,
            'status': 'RESOURCE_EXHAUSTED',
            'message': 'Quota exceeded',
          },
        }),
        429,
      );
    });

    final coach = TournamentCoachService.instance;
    coach.configureForTest(
      httpClient: mockClient,
      apiKeyOverride: 'TEST_MANAGED_GEMINI_KEY_429',
    );

    final res = await coach.generateAdvice(
      report: sampleReport(),
      persistToReport: false,
    );

    expect(res.success, false);
    expect(res.isRateLimited, true);
    expect(res.errorMessage, 'Limite gratuito momentaneo raggiunto, riprova tra un minuto');
    expect(callCount, 1); // Nessun retry automatico
  });
}
