import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/deck_model.dart';
import '../models/tournament_report.dart';
import 'auth_service.dart';
import 'storage_service.dart';

/// Stato attuale delle quote giornaliere Free Tier e cooldown anti-spam
class AiQuotaStatus {
  final int userUsed;
  final int userLimit;
  final int globalUsed;
  final int globalLimit;
  final int cooldownRemainingSeconds;
  final bool hasApiKey;

  const AiQuotaStatus({
    this.userUsed = 0,
    this.userLimit = TournamentCoachService.dailyUserLimit,
    this.globalUsed = 0,
    this.globalLimit = TournamentCoachService.dailyGlobalLimit,
    this.cooldownRemainingSeconds = 0,
    this.hasApiKey = false,
  });

  int get remainingUser => (userLimit - userUsed).clamp(0, userLimit);
  int get remainingGlobal => (globalLimit - globalUsed).clamp(0, globalLimit);
  bool get isUserLimitReached => remainingUser <= 0;
  bool get isGlobalLimitReached => remainingGlobal <= 0;
  bool get isDailyLimitReached => isUserLimitReached || isGlobalLimitReached;
}

/// Esito di una richiesta di analisi o follow-up verso Gemini 2.5 Flash
class AiAnalysisResult {
  final bool success;
  final String? advice;
  final String? errorMessage;
  final bool needsApiKey;
  final bool isRateLimited;
  final int cooldownSeconds;

  const AiAnalysisResult({
    required this.success,
    this.advice,
    this.errorMessage,
    this.needsApiKey = false,
    this.isRateLimited = false,
    this.cooldownSeconds = 0,
  });

  factory AiAnalysisResult.ok(String advice) => AiAnalysisResult(
        success: true,
        advice: advice,
      );

  factory AiAnalysisResult.failure(
    String message, {
    bool needsApiKey = false,
    bool isRateLimited = false,
    int cooldownSeconds = 0,
  }) =>
      AiAnalysisResult(
        success: false,
        errorMessage: message,
        needsApiKey: needsApiKey,
        isRateLimited: isRateLimited,
        cooldownSeconds: cooldownSeconds,
      );
}

class _QuotaExceededException implements Exception {
  final String scope; // 'user' | 'global'
  _QuotaExceededException(this.scope);
}

/// Coach AI basato esclusivamente sul piano gratuito di Gemini 2.5 Flash
/// con 3 livelli di protezione (3/giorno utente, 100/giorno globale, cooldown 15s + gestione 429).
class TournamentCoachService {
  static const String modelName = 'gemini-2.5-flash';
  static const int maxOutputTokens = 350;
  static const double temperature = 0.4;
  static const int dailyUserLimit = 3;
  static const int dailyGlobalLimit = 100;
  static const Duration cooldownDuration = Duration(seconds: 15);

  static const String _personalKeyPrefs = 'channel_gcc_gemini_personal_api_key';
  static const String _lastRequestPrefs = 'channel_gcc_ai_last_request_ms';
  static const String _localUserUsagePrefix = 'channel_gcc_ai_user_usage_';
  static const String _localGlobalUsagePrefix = 'channel_gcc_ai_global_usage_';
  static const String _envApiKey = String.fromEnvironment('GEMINI_API_KEY');

  static TournamentCoachService? _instance;
  TournamentCoachService._();
  static TournamentCoachService get instance =>
      _instance ??= TournamentCoachService._();

  final ValueNotifier<AiQuotaStatus> quotaNotifier =
      ValueNotifier<AiQuotaStatus>(const AiQuotaStatus());

  http.Client? _httpClientOverride;
  DateTime? _lastRequestAt;
  DateTime Function() _nowProvider = DateTime.now;
  String? _cachedProjectApiKey;

  @visibleForTesting
  void configureForTest({
    http.Client? httpClient,
    DateTime Function()? nowProvider,
  }) {
    _httpClientOverride = httpClient;
    _nowProvider = nowProvider ?? DateTime.now;
    _lastRequestAt = null;
    _cachedProjectApiKey = null;
  }

  @visibleForTesting
  void resetStateForTest() {
    _httpClientOverride = null;
    _nowProvider = DateTime.now;
    _lastRequestAt = null;
    _cachedProjectApiKey = null;
    quotaNotifier.value = const AiQuotaStatus();
  }

  String todayDateKey([DateTime? date]) {
    return DateFormat('yyyy-MM-dd').format(date ?? _nowProvider());
  }

  /// Legge la chiave personale salvata nelle Impostazioni Profilo
  Future<String?> getPersonalApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = prefs.getString(_personalKeyPrefs)?.trim() ?? '';
      return key.isNotEmpty ? key : null;
    } catch (_) {
      return null;
    }
  }

  /// Salva o rimuove la API Key personale gratuita di Google AI Studio
  Future<void> savePersonalApiKey(String rawKey) async {
    final clean = rawKey.trim();
    final prefs = await SharedPreferences.getInstance();
    if (clean.isEmpty) {
      await prefs.remove(_personalKeyPrefs);
    } else {
      await prefs.setString(_personalKeyPrefs, clean);
    }
    await refreshQuota();
  }

  Future<void> clearPersonalApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_personalKeyPrefs);
    await refreshQuota();
  }

  /// Risolve la chiave API:
  /// 1) Chiave personale nelle Impostazioni profilo
  /// 2) Build-time `--dart-define=GEMINI_API_KEY`
  /// 3) Chiave di progetto su Firestore `config/ai_settings` (solo utenti autenticati)
  Future<String?> resolveApiKey() async {
    final personal = await getPersonalApiKey();
    if (personal != null && personal.isNotEmpty) return personal;

    if (_envApiKey.trim().isNotEmpty) return _envApiKey.trim();

    if (_cachedProjectApiKey != null && _cachedProjectApiKey!.isNotEmpty) {
      return _cachedProjectApiKey;
    }

    if (_canUseFirestore) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('config')
            .doc('ai_settings')
            .get()
            .timeout(const Duration(seconds: 4));
        final data = doc.data();
        if (data != null) {
          final remoteKey = (data['gemini_api_key'] ?? data['apiKey'] ?? '')
              .toString()
              .trim();
          if (remoteKey.isNotEmpty) {
            _cachedProjectApiKey = remoteKey;
            return remoteKey;
          }
        }
      } catch (e) {
        debugPrint('Firestore ai_settings read skipped: $e');
      }
    }

    return null;
  }

  bool get _canUseFirestore {
    try {
      if (Firebase.apps.isEmpty) return false;
      final uid = AuthService.instance.currentUid;
      return uid != null && uid.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<int> getRemainingCooldownSeconds() async {
    DateTime? last = _lastRequestAt;
    if (last == null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final ms = prefs.getInt(_lastRequestPrefs);
        if (ms != null) {
          last = DateTime.fromMillisecondsSinceEpoch(ms);
          _lastRequestAt = last;
        }
      } catch (_) {}
    }
    if (last == null) return 0;

    final elapsed = _nowProvider().difference(last);
    if (elapsed.isNegative || elapsed >= cooldownDuration) return 0;
    final rem = (cooldownDuration - elapsed).inSeconds;
    return rem <= 0 ? 1 : rem;
  }

  Future<void> _recordRequestTimestamp() async {
    final now = _nowProvider();
    _lastRequestAt = now;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastRequestPrefs, now.millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Aggiorna lo stato della quota giornaliera senza consumare analisi
  Future<AiQuotaStatus> refreshQuota() async {
    final dateKey = todayDateKey();
    int userUsed = 0;
    int globalUsed = 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      userUsed = prefs.getInt('$_localUserUsagePrefix$dateKey') ?? 0;
      globalUsed = prefs.getInt('$_localGlobalUsagePrefix$dateKey') ?? 0;
    } catch (_) {}

    if (_canUseFirestore) {
      final uid = AuthService.instance.currentUid!;
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('ai_usage')
            .doc(dateKey)
            .get()
            .timeout(const Duration(seconds: 4));
        if (userDoc.exists && userDoc.data() != null) {
          final remoteUser = (userDoc.data()!['count'] as num?)?.toInt() ?? 0;
          if (remoteUser > userUsed) userUsed = remoteUser;
        }

        final globalDoc = await FirebaseFirestore.instance
            .collection('config')
            .doc('ai_global_quota_$dateKey')
            .get()
            .timeout(const Duration(seconds: 4));
        if (globalDoc.exists && globalDoc.data() != null) {
          final remoteGlobal = (globalDoc.data()!['count'] as num?)?.toInt() ?? 0;
          if (remoteGlobal > globalUsed) globalUsed = remoteGlobal;
        }
      } catch (e) {
        debugPrint('AI quota refresh fallback to local: $e');
      }
    }

    final cooldown = await getRemainingCooldownSeconds();
    final hasKey = (await getPersonalApiKey()) != null ||
        _envApiKey.trim().isNotEmpty ||
        (_cachedProjectApiKey?.isNotEmpty ?? false);

    final status = AiQuotaStatus(
      userUsed: userUsed,
      userLimit: dailyUserLimit,
      globalUsed: globalUsed,
      globalLimit: dailyGlobalLimit,
      cooldownRemainingSeconds: cooldown,
      hasApiKey: hasKey,
    );
    quotaNotifier.value = status;
    return status;
  }

  /// Esegue l'incremento atomico delle quote (3/giorno utente + 100/giorno globale)
  Future<AiQuotaStatus> _consumeQuotaAtomic() async {
    final dateKey = todayDateKey();
    final prefs = await SharedPreferences.getInstance();
    int localUser = prefs.getInt('$_localUserUsagePrefix$dateKey') ?? 0;
    int localGlobal = prefs.getInt('$_localGlobalUsagePrefix$dateKey') ?? 0;

    if (localUser >= dailyUserLimit) {
      throw _QuotaExceededException('user');
    }
    if (localGlobal >= dailyGlobalLimit) {
      throw _QuotaExceededException('global');
    }

    if (_canUseFirestore) {
      final uid = AuthService.instance.currentUid!;
      final firestore = FirebaseFirestore.instance;
      final userRef = firestore
          .collection('users')
          .doc(uid)
          .collection('ai_usage')
          .doc(dateKey);
      final globalRef = firestore
          .collection('config')
          .doc('ai_global_quota_$dateKey');

      final counts = await firestore.runTransaction<List<int>>((tx) async {
        final userSnap = await tx.get(userRef);
        final globalSnap = await tx.get(globalRef);

        final currentUserCount =
            (userSnap.data()?['count'] as num?)?.toInt() ?? 0;
        final currentGlobalCount =
            (globalSnap.data()?['count'] as num?)?.toInt() ?? 0;

        if (currentUserCount >= dailyUserLimit) {
          throw _QuotaExceededException('user');
        }
        if (currentGlobalCount >= dailyGlobalLimit) {
          throw _QuotaExceededException('global');
        }

        final nextUser = currentUserCount + 1;
        final nextGlobal = currentGlobalCount + 1;

        tx.set(
          userRef,
          {
            'count': nextUser,
            'date': dateKey,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        tx.set(
          globalRef,
          {
            'count': nextGlobal,
            'date': dateKey,
            'updatedAt': FieldValue.serverTimestamp(),
          },
        );
        return [nextUser, nextGlobal];
      });

      localUser = counts[0];
      localGlobal = counts[1];
    } else {
      localUser += 1;
      localGlobal += 1;
    }

    await prefs.setInt('$_localUserUsagePrefix$dateKey', localUser);
    await prefs.setInt('$_localGlobalUsagePrefix$dateKey', localGlobal);

    final status = AiQuotaStatus(
      userUsed: localUser,
      userLimit: dailyUserLimit,
      globalUsed: localGlobal,
      globalLimit: dailyGlobalLimit,
      cooldownRemainingSeconds: cooldownDuration.inSeconds,
      hasApiKey: true,
    );
    quotaNotifier.value = status;
    return status;
  }

  /// Costruisce il prompt completo con mazzo, lista completa, matchup, note turno e considerazioni
  String buildAnalysisPrompt({
    required TournamentReport report,
    DeckModel? matchingDeck,
    String? followUpQuestion,
  }) {
    final buffer = StringBuffer();
    final dateStr = DateFormat('dd/MM/yyyy').format(report.eventDate);
    final deckListText = matchingDeck?.decklist.trim() ?? '';

    buffer.writeln(
      'Sei un coach esperto di Pokémon GCC competitivo (formato Standard).',
    );
    if (followUpQuestion != null && followUpQuestion.trim().isNotEmpty) {
      buffer.writeln(
        'Rispondi in italiano al chiarimento richiesto dal giocatore in modo molto sintetico, pratico e diretto (massimo 90-120 parole, elenco puntato compatto).',
      );
    } else {
      buffer.writeln(
        'Rispondi in italiano in modo molto sintetico, pratico e diretto (MASSIMO 120-150 parole totali). '
        'Usa esattamente queste 3 sezioni in elenco puntato compatto:\n'
        '- **Criticità emerse**\n'
        '- **Cambi lista OUT/IN**\n'
        '- **Piano matchup**',
      );
    }

    buffer.writeln('\n--- DATI TORNEO ---');
    buffer.writeln('Evento: ${report.eventType} ($dateStr)'
        '${report.location.isNotEmpty ? ' @ ${report.location}' : ''}');
    buffer.writeln('Mazzo usato: ${report.deckUsed}');
    buffer.writeln(
      'Score finale: ${report.finalScoreDisplay} (Win Rate: ${report.winRateDisplay})'
      '${report.relativePlacementDisplay.isNotEmpty ? ' | Piazzamento: ${report.relativePlacementDisplay}' : ''}',
    );

    buffer.writeln('\n--- LISTA COMPLETA DEL MAZZO ---');
    if (deckListText.isNotEmpty) {
      buffer.writeln(deckListText);
    } else {
      buffer.writeln('(Lista carte non salvata in "I Miei Mazzi", analizza in base all\'archetipo "${report.deckUsed}")');
    }

    buffer.writeln('\n--- MATCHUP E NOTE PER TURNO ---');
    if (report.rounds.isEmpty) {
      buffer.writeln('Nessun turno registrato.');
    } else {
      for (final r in report.rounds) {
        final opp = r.opponentDeck.trim().isNotEmpty ? r.opponentDeck.trim() : 'Avversario n/d';
        final note = r.considerations.trim();
        buffer.writeln(
          'Turno ${r.roundNumber}: vs $opp -> ${r.outcome.label} (${r.outcome.code})'
          '${note.isNotEmpty ? ' | Note: $note' : ''}',
        );
      }
    }

    buffer.writeln('\n--- CONSIDERAZIONI FINALI ---');
    buffer.writeln(
      'Ha funzionato: ${report.whatWorked.trim().isNotEmpty ? report.whatWorked.trim() : 'Non compilato'}',
    );
    buffer.writeln(
      'Da migliorare: ${report.toImprove.trim().isNotEmpty ? report.toImprove.trim() : 'Non compilato'}',
    );

    if (followUpQuestion != null && followUpQuestion.trim().isNotEmpty) {
      if (report.aiAdvice.trim().isNotEmpty) {
        buffer.writeln('\n--- ANALISI PRECEDENTE ---');
        buffer.writeln(report.aiAdvice.trim());
      }
      buffer.writeln('\n--- DOMANDA DI FOLLOW-UP DEL GIOCATORE ---');
      buffer.writeln(followUpQuestion.trim());
    }

    return buffer.toString();
  }

  /// Genera i consigli AI iniziali (o li rigenera) e li salva su report + Firestore
  Future<AiAnalysisResult> generateAdvice({
    required TournamentReport report,
    DeckModel? matchingDeck,
    bool persistToReport = true,
  }) {
    return _executeGeminiRequest(
      report: report,
      matchingDeck: matchingDeck,
      followUpQuestion: null,
      persistToReport: persistToReport,
    );
  }

  /// Invia un chiarimento rapido usando la stessa quota e cooldown
  Future<AiAnalysisResult> askFollowUp({
    required TournamentReport report,
    required String question,
    DeckModel? matchingDeck,
    bool persistToReport = true,
  }) {
    final cleanQ = question.trim();
    if (cleanQ.isEmpty) {
      return Future.value(
        AiAnalysisResult.failure('Inserisci una domanda sul mazzo o sui matchup.'),
      );
    }
    return _executeGeminiRequest(
      report: report,
      matchingDeck: matchingDeck,
      followUpQuestion: cleanQ,
      persistToReport: persistToReport,
    );
  }

  Future<AiAnalysisResult> _executeGeminiRequest({
    required TournamentReport report,
    DeckModel? matchingDeck,
    String? followUpQuestion,
    required bool persistToReport,
  }) async {
    // 1. Protezione Livello 3: Cooldown anti-spam 15 secondi
    final cooldown = await getRemainingCooldownSeconds();
    if (cooldown > 0) {
      return AiAnalysisResult.failure(
        'Attendi ancora $cooldown secondi prima di una nuova analisi AI.',
        cooldownSeconds: cooldown,
      );
    }

    // 2. Verifica chiave API disponibile
    final apiKey = await resolveApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return AiAnalysisResult.failure(
        'Nessuna API Key Gemini configurata. Inserisci la tua chiave gratuita Google AI Studio nelle Impostazioni Account.',
        needsApiKey: true,
      );
    }

    // 3. Protezione Livelli 1 & 2: Quota utente (3/giorno) e globale (100/giorno)
    try {
      await _consumeQuotaAtomic();
    } on _QuotaExceededException catch (e) {
      await refreshQuota();
      final msg = e.scope == 'global'
          ? 'Limite gratuito giornaliero raggiunto (tetto globale app). Riprova domani!'
          : 'Limite gratuito giornaliero raggiunto (3/3 analisi oggi). Riprova domani!';
      return AiAnalysisResult.failure(msg);
    } catch (e) {
      return AiAnalysisResult.failure(
        'Impossibile verificare la quota gratuita al momento: $e',
      );
    }

    await _recordRequestTimestamp();

    // 4. Chiamata singola a Gemini 2.5 Flash con GenerationConfig rigida (nessun retry automatico!)
    final prompt = buildAnalysisPrompt(
      report: report,
      matchingDeck: matchingDeck,
      followUpQuestion: followUpQuestion,
    );

    final client = _httpClientOverride ?? http.Client();
    final shouldCloseClient = _httpClientOverride == null;
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$modelName:generateContent?key=${Uri.encodeQueryComponent(apiKey)}',
      );
      final body = jsonEncode({
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {
          'maxOutputTokens': maxOutputTokens,
          'temperature': temperature,
        },
      });

      final response = await client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: body,
          )
          .timeout(const Duration(seconds: 25));

      // Intercettazione pulita 429 / RESOURCE_EXHAUSTED senza retry
      if (response.statusCode == 429 ||
          response.body.toUpperCase().contains('RESOURCE_EXHAUSTED')) {
        return AiAnalysisResult.failure(
          'Limite gratuito momentaneo raggiunto, riprova tra un minuto',
          isRateLimited: true,
        );
      }

      if (response.statusCode == 400 ||
          response.statusCode == 401 ||
          response.statusCode == 403) {
        return AiAnalysisResult.failure(
          'API Key Gemini non valida o scaduta. Verificala nelle Impostazioni Account.',
          needsApiKey: true,
        );
      }

      if (response.statusCode != 200) {
        return AiAnalysisResult.failure(
          'Risposta non valida dal servizio AI (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>?;
      String? extractedText;
      if (candidates != null && candidates.isNotEmpty) {
        final content =
            (candidates.first as Map<String, dynamic>)['content'] as Map<String, dynamic>?;
        final parts = content?['parts'] as List<dynamic>?;
        if (parts != null && parts.isNotEmpty) {
          extractedText = parts
              .map((p) => (p as Map<String, dynamic>)['text']?.toString() ?? '')
              .join('')
              .trim();
        }
      }

      if (extractedText == null || extractedText.isEmpty) {
        return AiAnalysisResult.failure(
          'Gemini non ha restituito testo analizzabile. Riprova tra poco.',
        );
      }

      final String updatedAdviceText;
      if (followUpQuestion != null &&
          followUpQuestion.trim().isNotEmpty &&
          report.aiAdvice.trim().isNotEmpty) {
        updatedAdviceText =
            '${report.aiAdvice.trim()}\n\n**Chiarimento (${followUpQuestion.trim()}):**\n$extractedText';
      } else {
        updatedAdviceText = extractedText;
      }

      if (persistToReport) {
        final updatedReport = report.copyWith(aiAdvice: updatedAdviceText);
        await StorageService.instance.saveReport(updatedReport);
      }

      return AiAnalysisResult.ok(updatedAdviceText);
    } catch (e) {
      final upper = e.toString().toUpperCase();
      if (upper.contains('RESOURCE_EXHAUSTED') || upper.contains('429')) {
        return AiAnalysisResult.failure(
          'Limite gratuito momentaneo raggiunto, riprova tra un minuto',
          isRateLimited: true,
        );
      }
      return AiAnalysisResult.failure(
        'Connessione al Coach AI non riuscita. Verifica la rete e riprova.',
      );
    } finally {
      if (shouldCloseClient) {
        client.close();
      }
    }
  }
}
