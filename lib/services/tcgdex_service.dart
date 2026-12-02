import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Risultato di una carta trovata su TCGdex API v2
class TcgdexCardResult {
  final String id;
  final String localId;
  final String name;
  final String baseImageUrl;
  final String language;

  const TcgdexCardResult({
    required this.id,
    required this.localId,
    required this.name,
    required this.baseImageUrl,
    required this.language,
  });

  /// URL immagine ottimizzato per ritaglio/zoom artwork (600x825 WebP)
  String get highResUrl => _normalizeImageUrl(baseImageUrl, 'high.webp');

  /// URL immagine compatto per anteprime in griglia (245x337 WebP)
  String get lowResUrl => _normalizeImageUrl(baseImageUrl, 'low.webp');

  static String _normalizeImageUrl(String url, String suffix) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.endsWith('.webp') ||
        trimmed.endsWith('.png') ||
        trimmed.endsWith('.jpg') ||
        trimmed.endsWith('.jpeg')) {
      return trimmed;
    }
    return '$trimmed/$suffix';
  }
}

enum ParsedCardCategory { pokemon, trainer, energy, unknown }

/// Voce estratta da una decklist in formato Limitless / PTCGL
class ParsedDeckCard {
  final String name;
  final int count;
  final ParsedCardCategory category;
  final bool isRuleBox;
  final int orderIndex;

  const ParsedDeckCard({
    required this.name,
    required this.count,
    required this.category,
    required this.isRuleBox,
    required this.orderIndex,
  });
}

/// Servizio per parsing liste Limitless/PTCGL e ricerca carte/miniature tramite TCGdex API v2
class TcgdexService {
  static TcgdexService? _instance;
  TcgdexService._();
  static TcgdexService get instance => _instance ??= TcgdexService._();

  static const String _baseUrlIt = 'https://api.tcgdex.net/v2/it/cards';
  static const String _baseUrlEn = 'https://api.tcgdex.net/v2/en/cards';

  static final RegExp _ruleBoxRegex = RegExp(
    r'\b(ex|EX|GX|V|VMAX|VSTAR|V-UNION|Radiant|Lucente|Mega|TAG TEAM|Prism)\b',
  );

  static final RegExp _trainerKeywordRegex = RegExp(
    r"\b(ball|hammer|martello|orders|ordini|research|ricerca|candy|caramella|switch|scambio|catcher|poffin|vessel|stretcher|rod|amo|iono|kissara|arven|pepe|boss|professor|colress|stadium|stadio|temple|tempio|counter|prime|unfair|stamp|cape|belt|talisman|charm|bravery|energy search|super rod|night stretcher|earthen vessel|nest ball|ultra ball|buddy-buddy|rare candy|techno radar|forest seal|pokegear|pal pad|rescue|jamming|artazon|mesagoza|area zero|town store|lost vacuum|trekking|bicycle|energy retrieval|profe)\b",
    caseSensitive: false,
  );

  static final RegExp _energyKeywordRegex = RegExp(
    r'\b(energy|energia)\b',
    caseSensitive: false,
  );

  static final RegExp _signatureArchetypeTrainerRegex = RegExp(
    r'\b(hammer|martello|candy|caramella|technical machine|unfair stamp|maximum belt|sparkling crystal|hero.?s cape|prime catcher|grand tree|precious trolley|bravery charm|area zero)\b',
    caseSensitive: false,
  );

  /// Esegue il parsing di una lista in formato Limitless / PTCGL
  List<ParsedDeckCard> parseLimitlessList(String decklist) {
    if (decklist.trim().isEmpty) return [];

    final lines = decklist.split(RegExp(r'\r?\n'));
    ParsedCardCategory currentSection = ParsedCardCategory.unknown;
    final Map<String, ParsedDeckCard> aggregated = {};
    int orderCounter = 0;

    final sectionRegex = RegExp(
      r'^(pok[eé]mon|trainer|allenatore|allenatori|energy|energia|energie)\s*:\s*\d*',
      caseSensitive: false,
    );
    final totalLineRegex = RegExp(
      r'^(total\s*cards|totale\s*carte)\s*:',
      caseSensitive: false,
    );
    final cardLineRegex = RegExp(r'^\s*(\d+)\s+(.+?)\s*$');

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (totalLineRegex.hasMatch(line)) continue;

      final sectionMatch = sectionRegex.firstMatch(line);
      if (sectionMatch != null) {
        final label = sectionMatch.group(1)!.toLowerCase();
        if (label.startsWith('pok')) {
          currentSection = ParsedCardCategory.pokemon;
        } else if (label.startsWith('trainer') || label.startsWith('allenator')) {
          currentSection = ParsedCardCategory.trainer;
        } else {
          currentSection = ParsedCardCategory.energy;
        }
        continue;
      }

      final cardMatch = cardLineRegex.firstMatch(line);
      if (cardMatch == null) continue;

      final count = int.tryParse(cardMatch.group(1)!) ?? 0;
      if (count <= 0) continue;

      final cardName = _cleanCardName(cardMatch.group(2)!);
      if (cardName.isEmpty) continue;

      var category = currentSection;
      if (category == ParsedCardCategory.unknown) {
        if (_energyKeywordRegex.hasMatch(cardName) &&
            !_trainerKeywordRegex.hasMatch(cardName)) {
          category = ParsedCardCategory.energy;
        } else if (_ruleBoxRegex.hasMatch(cardName)) {
          category = ParsedCardCategory.pokemon;
        } else if (_trainerKeywordRegex.hasMatch(cardName)) {
          category = ParsedCardCategory.trainer;
        } else {
          category = ParsedCardCategory.pokemon;
        }
      }

      final isRuleBox = _ruleBoxRegex.hasMatch(cardName);
      final normalizedKey = cardName.toLowerCase();

      if (aggregated.containsKey(normalizedKey)) {
        final existing = aggregated[normalizedKey]!;
        aggregated[normalizedKey] = ParsedDeckCard(
          name: existing.name,
          count: existing.count + count,
          category: existing.category,
          isRuleBox: existing.isRuleBox || isRuleBox,
          orderIndex: existing.orderIndex,
        );
      } else {
        aggregated[normalizedKey] = ParsedDeckCard(
          name: cardName,
          count: count,
          category: category,
          isRuleBox: isRuleBox,
          orderIndex: orderCounter++,
        );
      }
    }

    return aggregated.values.toList();
  }

  /// Rimuove codici set e numero carta alla fine delle righe Limitless/PTCGL
  /// es. "4 Dragapult ex TWM 130" -> "Dragapult ex"
  /// es. "4 Crushing Hammer SVI 168" -> "Crushing Hammer"
  /// es. "1 Pikachu (SVP) 101" -> "Pikachu"
  String _cleanCardName(String raw) {
    var name = raw.trim();
    // Rimuove eventuali marcatori finali tipo "* ", "(reverse)", ecc.
    name = name.replaceAll(RegExp(r'\s*\*.*$'), '').trim();
    // Rimuove codice set tra parentesi + numero finale: "(TWM) 130" o "(PR-SV) 101"
    name = name.replaceAll(RegExp(r'\s*\([A-Za-z0-9-]{2,8}\)\s*[A-Za-z0-9-]+\s*$'), '');
    // Rimuove codice set standard + numero carta finale: "TWM 130", "SVI 168", "PR-SV 101", "MEE 13"
    name = name.replaceAll(RegExp(r'\s+[A-Z0-9-]{2,6}\s+\d+[a-zA-Z]?\s*$'), '');
    // Gestisce numeri alfanumerici tipo "GG35", "TG05", "SV107" preceduti da codice set
    name = name.replaceAll(RegExp(r'\s+[A-Z0-9-]{2,6}\s+(?:GG|TG|SV|RC|SH)\d+\s*$'), '');
    // Gestisce set "Energy" senza codice finale ma con "PH" / numero solo
    name = name.replaceAll(RegExp(r'\s+\d+\s*$'), '');
    return name.trim();
  }

  /// Estrae fino a 2 nomi di carte chiave dalla decklist:
  /// 1. Il Pokémon principale (più copie o rule-box ex/V/GX rilevante)
  /// 2. Il secondo elemento chiave (secondo Pokémon principale o carta Trainer/Item rilevante)
  List<String> extractKeyCardNames(String decklist) {
    final parsed = parseLimitlessList(decklist);
    if (parsed.isEmpty) return [];

    final pokemonList = parsed
        .where((c) => c.category == ParsedCardCategory.pokemon)
        .toList();
    final trainerList = parsed
        .where((c) => c.category == ParsedCardCategory.trainer)
        .toList();

    int scorePokemon(ParsedDeckCard c) =>
        (c.count * 10) + (c.isRuleBox ? 6 : 0);

    pokemonList.sort((a, b) {
      final scoreDiff = scorePokemon(b).compareTo(scorePokemon(a));
      if (scoreDiff != 0) return scoreDiff;
      return a.orderIndex.compareTo(b.orderIndex);
    });

    int scoreTrainer(ParsedDeckCard c) =>
        (c.count * 10) + (_signatureArchetypeTrainerRegex.hasMatch(c.name) ? 12 : 0);

    trainerList.sort((a, b) {
      final scoreDiff = scoreTrainer(b).compareTo(scoreTrainer(a));
      if (scoreDiff != 0) return scoreDiff;
      return a.orderIndex.compareTo(b.orderIndex);
    });

    final List<String> selected = [];

    if (pokemonList.isNotEmpty) {
      selected.add(pokemonList.first.name);

      final secondPoke = pokemonList.length > 1 ? pokemonList[1] : null;
      final topTrainer = trainerList.isNotEmpty ? trainerList.first : null;

      if (secondPoke != null && topTrainer != null) {
        final topTrainerIsSignature = _signatureArchetypeTrainerRegex.hasMatch(topTrainer.name);
        if (secondPoke.isRuleBox) {
          selected.add(secondPoke.name);
        } else if (topTrainerIsSignature && topTrainer.count >= 2) {
          selected.add(topTrainer.name);
        } else if (secondPoke.count >= topTrainer.count) {
          selected.add(secondPoke.name);
        } else {
          selected.add(topTrainer.name);
        }
      } else if (secondPoke != null) {
        selected.add(secondPoke.name);
      } else if (topTrainer != null) {
        selected.add(topTrainer.name);
      }
    } else if (trainerList.isNotEmpty) {
      selected.add(trainerList.first.name);
      if (trainerList.length > 1) {
        selected.add(trainerList[1].name);
      }
    }

    return selected.take(2).toList();
  }

  /// Interroga TCGdex API v2 per una lingua specifica ('it' o 'en')
  Future<List<TcgdexCardResult>> _queryEndpoint(
    String lang,
    String query, {
    int limit = 24,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) return [];

    final base = lang == 'it' ? _baseUrlIt : _baseUrlEn;
    final uri = Uri.parse('$base?name=${Uri.encodeQueryComponent(clean)}');

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return [];

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return [];

      final results = <TcgdexCardResult>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        final image = item['image'] as String?;
        final name = item['name'] as String?;
        final id = item['id'] as String?;
        if (image == null || image.trim().isEmpty || name == null || id == null) {
          continue;
        }
        results.add(
          TcgdexCardResult(
            id: id,
            localId: (item['localId'] as String?) ?? '',
            name: name,
            baseImageUrl: image,
            language: lang,
          ),
        );
        if (results.length >= limit) break;
      }
      return results;
    } catch (e) {
      debugPrint('TCGdex query ($lang, "$clean") error: $e');
      return [];
    }
  }

  /// Ricerca libera per modale manuale (interroga IT ed EN in parallelo e unisce i risultati)
  Future<List<TcgdexCardResult>> searchCards(String query, {int limit = 30}) async {
    final clean = query.trim();
    if (clean.isEmpty) return [];

    final responses = await Future.wait([
      _queryEndpoint('it', clean, limit: limit),
      _queryEndpoint('en', clean, limit: limit),
    ]);

    final itCards = responses[0];
    final enCards = responses[1];

    // Preferisce prima i risultati italiani, poi inglesi, evitando duplicati sulla stessa immagine
    final seenUrls = <String>{};
    final merged = <TcgdexCardResult>[];

    void addAllUnique(List<TcgdexCardResult> list) {
      // Ordina per set recenti (sv/me) con localId numerico basso per evitare solo secret rare
      final sorted = List<TcgdexCardResult>.from(list);
      sorted.sort((a, b) {
        final aExact = a.name.toLowerCase() == clean.toLowerCase() ? 0 : 1;
        final bExact = b.name.toLowerCase() == clean.toLowerCase() ? 0 : 1;
        if (aExact != bExact) return aExact.compareTo(bExact);

        final aModern = (a.id.startsWith('sv') || a.id.startsWith('me')) ? 0 : 1;
        final bModern = (b.id.startsWith('sv') || b.id.startsWith('me')) ? 0 : 1;
        if (aModern != bModern) return aModern.compareTo(bModern);

        final aNum = int.tryParse(a.localId) ?? 999;
        final bNum = int.tryParse(b.localId) ?? 999;
        return aNum.compareTo(bNum);
      });

      for (final card in sorted) {
        if (seenUrls.add(card.highResUrl)) {
          merged.add(card);
          if (merged.length >= limit) break;
        }
      }
    }

    addAllUnique(itCards);
    if (merged.length < limit) {
      addAllUnique(enCards);
    }

    return merged;
  }

  /// Trova l'URL miniatura migliore per un nome carta (prima IT, fallback EN, poi variante base)
  Future<String?> findBestCardIconUrl(String cardName) async {
    final clean = cardName.trim();
    if (clean.isEmpty) return null;

    Future<String?> tryLookup(String term) async {
      // Prima prova endpoint italiano come richiesto, con fallback inglese
      var results = await _queryEndpoint('it', term, limit: 15);
      if (results.isEmpty) {
        results = await _queryEndpoint('en', term, limit: 15);
      }
      if (results.isEmpty) return null;

      results.sort((a, b) {
        final aExact = a.name.toLowerCase() == term.toLowerCase() ? 0 : 1;
        final bExact = b.name.toLowerCase() == term.toLowerCase() ? 0 : 1;
        if (aExact != bExact) return aExact.compareTo(bExact);

        final aModern = (a.id.startsWith('sv') || a.id.startsWith('me')) ? 0 : 1;
        final bModern = (b.id.startsWith('sv') || b.id.startsWith('me')) ? 0 : 1;
        if (aModern != bModern) return aModern.compareTo(bModern);

        final aNum = int.tryParse(a.localId) ?? 999;
        final bNum = int.tryParse(b.localId) ?? 999;
        return aNum.compareTo(bNum);
      });

      return results.first.highResUrl;
    }

    final direct = await tryLookup(clean);
    if (direct != null) return direct;

    // Fallback se il nome contiene suffissi/prefissi speciali (es. "Mega Kangaskhan ex" -> "Kangaskhan ex" -> "Kangaskhan")
    var simplified = clean
        .replaceAll(RegExp(r'^(Mega|M)\s+', caseSensitive: false), '')
        .trim();
    if (simplified != clean && simplified.isNotEmpty) {
      final res = await tryLookup(simplified);
      if (res != null) return res;
    }

    final baseOnly = simplified
        .replaceAll(RegExp(r'\s+(ex|EX|GX|V|VMAX|VSTAR)\s*$'), '')
        .trim();
    if (baseOnly != simplified && baseOnly.isNotEmpty) {
      return await tryLookup(baseOnly);
    }

    return null;
  }

  /// Rileva automaticamente fino a 2 URL di miniature dalla lista Limitless / PTCGL
  Future<List<String>> autoDetectDeckIcons(String decklist) async {
    final keyNames = extractKeyCardNames(decklist);
    if (keyNames.isEmpty) return [];

    final urls = await Future.wait(keyNames.map(findBestCardIconUrl));
    return urls.whereType<String>().where((u) => u.isNotEmpty).take(2).toList();
  }
}
