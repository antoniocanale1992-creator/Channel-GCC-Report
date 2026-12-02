import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'image_probe_stub.dart'
    if (dart.library.js_interop) 'image_probe_web.dart';
import 'tcgdex_service.dart';

/// Opzione icona selezionabile per il mazzo (stile pixel-art trasparente Limitless TCG)
class LimitlessIconOption {
  final String title;
  final String subtitle;
  final String url;
  final bool isItem;

  const LimitlessIconOption({
    required this.title,
    required this.subtitle,
    required this.url,
    this.isItem = false,
  });
}

class _ArchetypeItemSpec {
  final String titleIt;
  final String titleEn;
  final String subtitle;
  final String spriteFile;
  final List<String> keywords;

  const _ArchetypeItemSpec({
    required this.titleIt,
    required this.titleEn,
    required this.subtitle,
    required this.spriteFile,
    required this.keywords,
  });

  String get url =>
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/$spriteFile';
}

/// Servizio per risolvere miniature pixel-art trasparenti stile Limitless TCG:
/// 1) Pokémon via CDN diretta Limitless (`r2.limitlesstcg.net/pokemon/gen9/{slug}.png`) con fallback PokéAPI.
/// 2) Carte Strumento / Allenatore tramite libreria interna curata con sprite ufficiali PokéAPI Items.
class LimitlessIconsService {
  static LimitlessIconsService? _instance;
  LimitlessIconsService._();
  static LimitlessIconsService get instance =>
      _instance ??= LimitlessIconsService._();

  static const String _limitlessBase =
      'https://r2.limitlesstcg.net/pokemon/gen9';
  static const String _pokeApiBase = 'https://pokeapi.co/api/v2/pokemon';

  /// Libreria curata di Icone Archetipo TCG (Strumenti / Allenatori / Energie)
  static const List<_ArchetypeItemSpec> _archetypeItems = [
    _ArchetypeItemSpec(
      titleIt: 'Martello Dirompente',
      titleEn: 'Crushing Hammer',
      subtitle: 'Controllo / Rimozione Energie',
      spriteFile: 'iron-ball.png',
      keywords: [
        'martello',
        'martelli',
        'martello dirompente',
        'supermartello',
        'crushing hammer',
        'enhanced hammer',
        'hammer',
        'controllo',
        'control',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Caramella Rara',
      titleEn: 'Rare Candy',
      subtitle: 'Evoluzione Fase 2',
      spriteFile: 'rare-candy.png',
      keywords: [
        'caramella',
        'caramella rara',
        'rare candy',
        'candy',
        'evoluzione',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Ultra Ball',
      titleEn: 'Ultra Ball',
      subtitle: 'Ricerca Pokémon',
      spriteFile: 'ultra-ball.png',
      keywords: ['ultra ball', 'ultraball', 'ultra', 'ball', 'pokeball'],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Master Ball (ACE SPEC)',
      titleEn: 'Master Ball',
      subtitle: 'ACE SPEC / Ricerca',
      spriteFile: 'master-ball.png',
      keywords: ['master ball', 'masterball', 'master', 'ace spec', 'asso'],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Minor Ball',
      titleEn: 'Nest Ball',
      subtitle: 'Ricerca Pokémon Base',
      spriteFile: 'nest-ball.png',
      keywords: ['minor ball', 'nest ball', 'nest', 'base', 'ball'],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Peso Ball di Hisui',
      titleEn: 'Hisuian Heavy Ball',
      subtitle: 'Recupero Premi',
      spriteFile: 'heavy-ball.png',
      keywords: ['peso ball', 'heavy ball', 'hisuian heavy ball', 'heavy', 'ball'],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Poké Ball / Poffin',
      titleEn: 'Buddy-Buddy Poffin',
      subtitle: 'Setup Base / Poffin',
      spriteFile: 'poke-ball.png',
      keywords: [
        'poke ball',
        'pokeball',
        'poffin',
        'buddy-buddy poffin',
        'spuntino',
        'setup',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Macchina Tecnica (TM)',
      titleEn: 'Technical Machine',
      subtitle: 'TM Evoluzione / Devoluzione',
      spriteFile: 'tm-normal.png',
      keywords: [
        'macchina tecnica',
        'tm',
        'technical machine',
        'evolution',
        'devolution',
        'turbo',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Scambio / Fune di Fuga',
      titleEn: 'Switch / Escape Rope',
      subtitle: 'Mobilità / Ristoro',
      spriteFile: 'escape-rope.png',
      keywords: [
        'scambio',
        'switch',
        'fune',
        'escape rope',
        'prime catcher',
        'ristoro',
        'ritirata',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Ricerca Accademica / Aiuto',
      titleEn: "Professor's Research",
      subtitle: 'Pescata / Supporter',
      spriteFile: 'exp-share.png',
      keywords: [
        'ricerca',
        'professor',
        'research',
        'ricerca accademica',
        'iono',
        'kissara',
        'arven',
        'pepe',
        'ciphermaniac',
        'allenatore',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Timbro Ingiusto / Red Card',
      titleEn: 'Unfair Stamp / Judge',
      subtitle: 'Controllo Mano Avversaria',
      spriteFile: 'red-card.png',
      keywords: [
        'carta rossa',
        'red card',
        'unfair stamp',
        'timbro',
        'giudice',
        'judge',
        'disruption',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Fascia Scelta / Maximum Belt',
      titleEn: 'Choice Belt / Maximum Belt',
      subtitle: 'Oggetto Pokémon / Danno',
      spriteFile: 'choice-band.png',
      keywords: [
        'fascia',
        'cintura',
        'choice belt',
        'choice band',
        'maximum belt',
        'vitality band',
        'defiance band',
        'tool',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Avanzi / Amuleto / Ristoro',
      titleEn: 'Leftovers / Bravery Charm',
      subtitle: 'Stall / Cura / PS',
      spriteFile: 'leftovers.png',
      keywords: [
        'avanzi',
        'leftovers',
        'amuleto',
        'bravery charm',
        'charm',
        'ristoro',
        'stall',
        'snorlax',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Barella Notturna / Super Amo',
      titleEn: 'Night Stretcher / Super Rod',
      subtitle: 'Recupero Scarti',
      spriteFile: 'max-revive.png',
      keywords: [
        'barella',
        'night stretcher',
        'super amo',
        'super rod',
        'revitalizzante',
        'max revive',
        'recupero',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Counter Catcher / Ordini',
      titleEn: "Counter Catcher / Boss's Orders",
      subtitle: 'Gusto / Richiamo Panchina',
      spriteFile: 'focus-sash.png',
      keywords: [
        'counter catcher',
        'acchiappapokemon',
        'ordini',
        'boss',
        'orders',
        'focalnastro',
        'focus sash',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Giara Terrestre / Energia',
      titleEn: 'Earthen Vessel / Energy',
      subtitle: 'Accelerazione / Ricerca Energie',
      spriteFile: 'metal-coat.png',
      keywords: [
        'energia',
        'energy',
        'giara',
        'earthen vessel',
        'vessel',
        'energy search',
        'metal',
        'retrieval',
      ],
    ),
    _ArchetypeItemSpec(
      titleIt: 'Stadio / Area Zero',
      titleEn: 'Stadium / Area Zero',
      subtitle: 'Carte Stadio',
      spriteFile: 'town-map.png',
      keywords: [
        'stadio',
        'stadium',
        'area zero',
        'artazon',
        'pokestop',
        'town store',
        'mappa',
      ],
    ),
  ];

  /// Mappa di alias comuni italiani -> slug inglesi Limitless
  static const Map<String, String> _italianNameAliases = {
    'ferromano': 'iron-hands',
    'furia tonante': 'raging-bolt',
    'furiatonante': 'raging-bolt',
    'luna ruggente': 'roaring-moon',
    'lunaruggente': 'roaring-moon',
    'ferrocervo': 'iron-valiant',
    'ferroverro': 'iron-crown',
    'ferrotesta': 'iron-crown',
    'acque increspate': 'walking-wake',
    'vampata ardente': 'gouging-fire',
    'crinealato': 'flutter-mane',
    'tipo zero': 'type-null',
    'silvally': 'silvally',
    'ogerpon pozzo': 'ogerpon-wellspring',
    'ogerpon fondamenta': 'ogerpon-cornerstone',
    'ogerpon focolare': 'ogerpon-hearthflame',
    'ursaluna luna cremisi': 'ursaluna-bloodmoon',
  };

  /// Pokémon meta suggeriti di default quando la ricerca è vuota
  static const List<String> _featuredPokemonNames = [
    'Dragapult',
    'Charizard',
    'Gardevoir',
    'Raging Bolt',
    'Gholdengo',
    'Slowking',
    'Pidgeot',
    'Dusknoir',
    'Ogerpon',
    'Terapagos',
    'Iron Hands',
    'Miraidon',
  ];

  /// Normalizza un nome Pokémon (da lista Limitless o ricerca utente IT/EN) nello slug ufficiale Limitless
  String toLimitlessSlug(String rawName) {
    var name = rawName.trim().toLowerCase();
    if (name.isEmpty) return '';

    // Rimuove prefissi possessivi di Allenatori ("N's ", "Iono's ", "Lillie's ", "Team Rocket's ", ecc.)
    name = name.replaceAll(
      RegExp(r"^(?:team\s+rocket's|team\s+magma's|team\s+aqua's|[a-z]+(?:\s+[a-z]+)?'s)\s+"),
      '',
    );

    // Rimuove prefissi e suffissi TCG
    name = name.replaceAll(RegExp(r'^(radiant|lucente|shining|dark|light)\s+'), '');
    name = name.replaceAll(RegExp(r'[◇☆*]'), '');
    name = name.replaceAll(
      RegExp(r'\s*[- ]\s*(ex|gx|vstar|vmax|v-union|v|prism\s*star|lv\.?\s*x)\s*$'),
      '',
    );
    name = name.trim();

    if (_italianNameAliases.containsKey(name)) {
      return _italianNameAliases[name]!;
    }

    // Forme speciali Ogerpon
    if (name.contains('ogerpon')) {
      if (name.contains('wellspring') || name.contains('pozzo')) {
        return 'ogerpon-wellspring';
      }
      if (name.contains('cornerstone') || name.contains('fondamenta')) {
        return 'ogerpon-cornerstone';
      }
      if (name.contains('hearthflame') || name.contains('focolare')) {
        return 'ogerpon-hearthflame';
      }
      return 'ogerpon';
    }

    // Bloodmoon Ursaluna
    if (name.contains('ursaluna') &&
        (name.contains('bloodmoon') || name.contains('luna cremisi'))) {
      return 'ursaluna-bloodmoon';
    }

    // Forme Origine (Palkia, Dialga, Giratina)
    final originMatch = RegExp(r'^(?:origin\s+forme\s+)?(palkia|dialga|giratina)(?:\s+origin[e]?)?$')
        .firstMatch(name);
    if (originMatch != null && name.contains('origin')) {
      return '${originMatch.group(1)}-origin';
    }

    // Calyrex / Urshifu / Necrozma
    if (name.contains('ice rider calyrex')) return 'calyrex-ice';
    if (name.contains('shadow rider calyrex')) return 'calyrex-shadow';
    if (name.contains('rapid strike urshifu')) return 'urshifu-rapid-strike';
    if (name.contains('single strike urshifu')) return 'urshifu';
    if (name.contains('dusk mane necrozma')) return 'necrozma-dusk';
    if (name.contains('dawn wings necrozma')) return 'necrozma-dawn';

    // Forme regionali & Mega (sia formato inglese "Galarian Slowking" che italiano "Slowking di Galar")
    String? formSuffix;
    if (name.startsWith('galarian ')) {
      name = name.substring('galarian '.length).trim();
      formSuffix = 'galar';
    } else if (name.endsWith(' di galar')) {
      name = name.substring(0, name.length - ' di galar'.length).trim();
      formSuffix = 'galar';
    } else if (name.startsWith('alolan ')) {
      name = name.substring('alolan '.length).trim();
      formSuffix = 'alola';
    } else if (name.endsWith(' di alola')) {
      name = name.substring(0, name.length - ' di alola'.length).trim();
      formSuffix = 'alola';
    } else if (name.startsWith('hisuian ')) {
      name = name.substring('hisuian '.length).trim();
      formSuffix = 'hisui';
    } else if (name.endsWith(' di hisui')) {
      name = name.substring(0, name.length - ' di hisui'.length).trim();
      formSuffix = 'hisui';
    } else if (name.startsWith('paldean ')) {
      name = name.substring('paldean '.length).trim();
      if (name != 'clodsire') {
        formSuffix = 'paldea';
      }
    } else if (name.endsWith(' di paldea')) {
      name = name.substring(0, name.length - ' di paldea'.length).trim();
      if (name != 'clodsire') {
        formSuffix = 'paldea';
      }
    } else if (name.startsWith('mega ')) {
      name = name.substring('mega '.length).trim();
      formSuffix = 'mega';
    } else if (name.startsWith('m ')) {
      name = name.substring(2).trim();
      formSuffix = 'mega';
    }

    // Pulizia punteggiatura e conversione in kebab-case
    name = name
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll("'", '')
        .replaceAll('’', '')
        .replaceAll(':', '')
        .replaceAll('.', ' ')
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^a-z0-9-]'), '')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');

    if (name.isEmpty) return '';
    if (formSuffix != null && !name.endsWith('-$formSuffix')) {
      return '$name-$formSuffix';
    }
    return name;
  }

  /// Costruisce l'URL sprite primario ufficiale stile Limitless TCG
  String getLimitlessPrimaryUrl(String slug) {
    return '$_limitlessBase/$slug.png';
  }

  /// Cerca nella libreria curata di Icone Archetipo TCG (IT & EN)
  List<LimitlessIconOption> searchArchetypeItems(String query) {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) {
      return _archetypeItems
          .take(8)
          .map(
            (item) => LimitlessIconOption(
              title: item.titleIt,
              subtitle: item.subtitle,
              url: item.url,
              isItem: true,
            ),
          )
          .toList();
    }

    final matches = <_ArchetypeItemSpec>[];
    for (final item in _archetypeItems) {
      final inTitle = item.titleIt.toLowerCase().contains(clean) ||
          item.titleEn.toLowerCase().contains(clean) ||
          item.subtitle.toLowerCase().contains(clean);
      final inKeywords = item.keywords.any(
        (k) => k.contains(clean) || clean.contains(k),
      );
      if (inTitle || inKeywords) {
        matches.add(item);
      }
    }

    return matches
        .map(
          (item) => LimitlessIconOption(
            title: item.titleIt,
            subtitle: item.subtitle,
            url: item.url,
            isItem: true,
          ),
        )
        .toList();
  }

  /// Trova lo sprite migliore per una carta Trainer/Item (es. "Crushing Hammer" -> iron-ball.png)
  String? resolveArchetypeItemUrl(String cardName) {
    final clean = cardName.trim().toLowerCase();
    if (clean.isEmpty) return null;

    // Priorità a corrispondenza esatta su keyword
    for (final item in _archetypeItems) {
      if (item.titleEn.toLowerCase() == clean ||
          item.titleIt.toLowerCase() == clean ||
          item.keywords.any((k) => k == clean)) {
        return item.url;
      }
    }

    // Altrimenti corrispondenza parziale
    for (final item in _archetypeItems) {
      if (item.keywords.any((k) => clean.contains(k) || k.contains(clean))) {
        return item.url;
      }
    }
    return null;
  }

  /// Risolve l'URL sprite di un Pokémon:
  /// 1. Prova `https://r2.limitlesstcg.net/pokemon/gen9/{slug}.png`
  /// 2. In caso di 404, interroga PokéAPI per ottenere l'ID e usa gli sprite icone PokéAPI
  Future<String?> resolvePokemonSpriteUrl(String rawName) async {
    final slug = toLimitlessSlug(rawName);
    if (slug.isEmpty) return null;

    // 1. CDN diretta Limitless TCG
    final primaryUrl = getLimitlessPrimaryUrl(slug);
    if (await probeImageUrlExists(primaryUrl)) {
      return primaryUrl;
    }

    // Se aveva suffisso -mega/-galar/... prova anche la forma base su Limitless
    final baseSlug = slug.replaceAll(RegExp(r'-(mega|galar|alola|hisui|paldea)$'), '');
    if (baseSlug != slug) {
      final basePrimary = getLimitlessPrimaryUrl(baseSlug);
      if (await probeImageUrlExists(basePrimary)) {
        return basePrimary;
      }
    }

    // 2. Fallback automatico su PokéAPI icons / sprites
    final fallbackUrl = await _resolvePokeApiFallbackUrl(slug) ??
        (baseSlug != slug ? await _resolvePokeApiFallbackUrl(baseSlug) : null);
    return fallbackUrl;
  }

  Future<String?> _resolvePokeApiFallbackUrl(String slug) async {
    try {
      final res = await http
          .get(Uri.parse('$_pokeApiBase/$slug'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      final id = decoded['id'] as int?;
      if (id == null) return null;

      final candidates = <String>[
        if (id <= 898)
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-viii/sword-shield/icons/$id.png',
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-ix/scarlet-violet/icons/$id.png',
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/$id.png',
      ];

      for (final candidate in candidates) {
        if (await probeImageUrlExists(candidate)) {
          return candidate;
        }
      }
    } catch (e) {
      debugPrint('PokéAPI fallback error ($slug): $e');
    }
    return null;
  }

  /// Ricerca unificata (Pokémon Limitless + Icone Archetipo Strumenti IT/EN)
  Future<List<LimitlessIconOption>> searchIcons(String query) async {
    final clean = query.trim();

    if (clean.isEmpty) {
      final defaultPokemon = _featuredPokemonNames.map(
        (name) {
          final slug = toLimitlessSlug(name);
          return LimitlessIconOption(
            title: name,
            subtitle: 'Pokémon • Limitless Sprite',
            url: getLimitlessPrimaryUrl(slug),
            isItem: false,
          );
        },
      ).toList();
      final defaultItems = searchArchetypeItems('');
      return [...defaultPokemon, ...defaultItems];
    }

    final itemMatches = searchArchetypeItems(clean);
    final List<LimitlessIconOption> pokemonMatches = [];

    final slug = toLimitlessSlug(clean);
    if (slug.isNotEmpty) {
      // Controlla la forma principale + eventuali varianti regionali comuni se cercato nome base
      final candidateSlugs = <String>[slug];
      if (!slug.contains('-')) {
        if (slug == 'slowking' || slug == 'moltres' || slug == 'articuno' || slug == 'zapdos') {
          candidateSlugs.add('$slug-galar');
        } else if (slug == 'ogerpon') {
          candidateSlugs.addAll([
            'ogerpon-wellspring',
            'ogerpon-cornerstone',
            'ogerpon-hearthflame',
          ]);
        } else if (slug == 'kangaskhan') {
          candidateSlugs.add('kangaskhan-mega');
        } else if (slug == 'ursaluna') {
          candidateSlugs.add('ursaluna-bloodmoon');
        } else if (slug == 'zoroark') {
          candidateSlugs.add('zoroark-hisui');
        }
      }

      // Verifica in parallelo le varianti candidate
      final resolvedUrls = await Future.wait(
        candidateSlugs.map((s) => resolvePokemonSpriteUrl(s)),
      );

      final seenUrls = <String>{};
      for (int i = 0; i < candidateSlugs.length; i++) {
        final url = resolvedUrls[i];
        if (url != null && seenUrls.add(url)) {
          final label = _formatSlugDisplay(candidateSlugs[i]);
          pokemonMatches.add(
            LimitlessIconOption(
              title: label,
              subtitle: url.contains('limitlesstcg.net')
                  ? 'Pokémon • Limitless Sprite'
                  : 'Pokémon • PokéAPI Icon',
              url: url,
              isItem: false,
            ),
          );
        }
      }
    }

    // Se la query corrisponde soprattutto a strumenti (es. "martello"), mostra prima gli strumenti
    final hasDirectItemMatch = itemMatches.isNotEmpty;
    if (hasDirectItemMatch && pokemonMatches.isEmpty) {
      return itemMatches;
    }

    return [...pokemonMatches, ...itemMatches];
  }

  String _formatSlugDisplay(String slug) {
    return slug
        .split('-')
        .where((s) => s.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  /// Auto-detect intelligente dalla lista Limitless / PTCGL:
  /// Estrae il Pokémon principale + il secondo Pokémon principale o carta Trainer/Item chiave,
  /// restituendo gli URL trasparenti stile Limitless TCG.
  Future<List<String>> autoDetectDeckIcons(String decklist) async {
    final parsed = TcgdexService.instance.parseLimitlessList(decklist);
    if (parsed.isEmpty) return [];

    final keyNames = TcgdexService.instance.extractKeyCardNames(decklist);
    if (keyNames.isEmpty) return [];

    final parsedByName = {
      for (final card in parsed) card.name.toLowerCase(): card,
    };

    Future<String?> resolveCardName(String name) async {
      final cardInfo = parsedByName[name.toLowerCase()];
      if (cardInfo?.category == ParsedCardCategory.trainer) {
        return resolveArchetypeItemUrl(name);
      }

      // Prova prima come Pokémon (Limitless CDN + fallback PokéAPI)
      final pokeUrl = await resolvePokemonSpriteUrl(name);
      if (pokeUrl != null) return pokeUrl;

      // Fallback su eventuale Item archetipo
      return resolveArchetypeItemUrl(name);
    }

    final resolved = await Future.wait(keyNames.map(resolveCardName));
    final result = <String>[];
    for (final url in resolved) {
      if (url != null && url.isNotEmpty && !result.contains(url)) {
        result.add(url);
      }
      if (result.length >= 2) break;
    }

    return result;
  }

  /// Riconosce gli URL delle vecchie miniature card intere di TCGdex (da migrare)
  static bool isLegacyCardUrl(String url) {
    return url.contains('assets.tcgdex.net');
  }

  /// Risolve fino a 2 miniature partendo dal solo titolo del mazzo (es. "Dragapult ex / Dusknoir")
  Future<List<String>> resolveIconsFromTitle(String deckName) async {
    final parts = deckName
        .split(RegExp(r'\s*[/+&]\s*'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return [];

    final urls = await Future.wait(parts.map((part) async {
      final item = resolveArchetypeItemUrl(part);
      if (item != null) return item;
      return resolvePokemonSpriteUrl(part);
    }));

    return urls.whereType<String>().where((u) => u.isNotEmpty).toSet().take(2).toList();
  }
}
