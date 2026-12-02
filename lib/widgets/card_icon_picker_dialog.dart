import 'package:flutter/material.dart';
import '../services/tcgdex_service.dart';
import '../theme/app_theme.dart';
import 'deck_icons_avatar.dart';

/// Finestra modale per la ricerca manuale di miniature Pokémon / Strumenti su TCGdex (IT & EN)
class CardIconPickerDialog extends StatefulWidget {
  final int slotIndex;
  final String? initialQuery;

  const CardIconPickerDialog({
    super.key,
    required this.slotIndex,
    this.initialQuery,
  });

  static Future<String?> show(
    BuildContext context, {
    required int slotIndex,
    String? initialQuery,
  }) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => CardIconPickerDialog(
        slotIndex: slotIndex,
        initialQuery: initialQuery,
      ),
    );
  }

  @override
  State<CardIconPickerDialog> createState() => _CardIconPickerDialogState();
}

class _CardIconPickerDialogState extends State<CardIconPickerDialog> {
  late final TextEditingController _searchController;
  List<TcgdexCardResult> _results = [];
  bool _isLoading = false;
  bool _hasSearched = false;

  static const List<String> _quickQueries = [
    'Dragapult ex',
    'Charizard ex',
    'Gardevoir ex',
    'Slowking',
    'Martello',
    'Ultra Ball',
  ];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery ?? '');
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _performSearch(widget.initialQuery!);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _hasSearched = true;
    });

    final cards = await TcgdexService.instance.searchCards(query, limit: 30);
    if (!mounted) return;

    setState(() {
      _results = cards;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final slotLabel = widget.slotIndex == 0
        ? 'Miniatura 1 (Pokémon Principale)'
        : 'Miniatura 2 (2° Pokémon / Strumento)';

    return Dialog(
      backgroundColor: AppTheme.darkSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppTheme.darkBorder, width: 1.3),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Intestazione
              Row(
                children: [
                  const Icon(Icons.image_search_rounded, color: AppTheme.ultraBallGold, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slotLabel,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const Text(
                          'Cerca Pokémon, Strumenti o Allenatori (IT / EN)',
                          style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Barra di ricerca
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _performSearch,
                      decoration: InputDecoration(
                        hintText: 'Es. Slowking, Martello, Dragapult...',
                        prefixIcon: const Icon(Icons.search, color: AppTheme.ultraBallGold, size: 20),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18, color: AppTheme.textMuted),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.ultraBallGold,
                      foregroundColor: const Color(0xFF0F172A),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    ),
                    onPressed: () => _performSearch(_searchController.text),
                    child: const Text('Cerca', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Suggerimenti rapidi
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _quickQueries.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, idx) {
                    final q = _quickQueries[idx];
                    return ActionChip(
                      label: Text(q, style: const TextStyle(fontSize: 11)),
                      backgroundColor: AppTheme.inputFill,
                      onPressed: () {
                        _searchController.text = q;
                        _performSearch(q);
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              // Griglia Anteprime
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: AppTheme.ultraBallGold),
                            SizedBox(height: 10),
                            Text(
                              'Ricerca carte su TCGdex...',
                              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      )
                    : !_hasSearched
                        ? const Center(
                            child: Text(
                              'Digita il nome di un Pokémon o di una carta Strumento\n(es. "Slowking", "Martello", "Crushing Hammer")',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                            ),
                          )
                        : _results.isEmpty
                            ? const Center(
                                child: Text(
                                  'Nessuna carta trovata.\nProva con un nome parziale o in inglese.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                                ),
                              )
                            : GridView.builder(
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                  childAspectRatio: 0.78,
                                ),
                                itemCount: _results.length,
                                itemBuilder: (context, idx) {
                                  final card = _results[idx];
                                  return InkWell(
                                    onTap: () => Navigator.pop(context, card.highResUrl),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: AppTheme.inputFill,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppTheme.darkBorder),
                                      ),
                                      padding: const EdgeInsets.all(5),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(
                                            child: CardArtworkPreviewBox(
                                              imageUrl: card.lowResUrl,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            card.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${card.language.toUpperCase()} • ${card.id}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 9,
                                              color: AppTheme.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
