import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/deck_model.dart';
import '../services/limitless_icons_service.dart';
import '../services/storage_service.dart';
import '../services/sync_service.dart';
import '../services/tcgdex_service.dart';
import '../theme/app_theme.dart';
import '../widgets/card_icon_picker_dialog.dart';
import '../widgets/deck_icons_row.dart';
import '../widgets/sprite_image.dart';
import '../widgets/tcg_playmat_background.dart';

/// Schermata per la gestione e consultazione dei propri mazzi Pokémon GCC
/// Include rilevamento automatico miniature da liste Limitless/PTCGL, ricerca TCGdex e sync real-time.
class DeckManagerScreen extends StatefulWidget {
  const DeckManagerScreen({super.key});

  @override
  State<DeckManagerScreen> createState() => _DeckManagerScreenState();
}

class _DeckManagerScreenState extends State<DeckManagerScreen> {
  List<DeckModel> _decks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    SyncService.instance.dataVersionNotifier.addListener(_onDataChanged);
    _loadDecks();
  }

  @override
  void dispose() {
    SyncService.instance.dataVersionNotifier.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) {
      _loadDecks(showSpinner: false);
    }
  }

  Future<void> _loadDecks({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() => _isLoading = true);
    }
    final list = await StorageService.instance.getDecks();
    if (mounted) {
      setState(() {
        _decks = list;
        _isLoading = false;
      });
    }
    _migrateLegacyIcons(list);
  }

  Future<void> _migrateLegacyIcons(List<DeckModel> decks) async {
    bool anyUpdated = false;
    for (final deck in decks) {
      final hasLegacy = deck.iconUrls.any(LimitlessIconsService.isLegacyCardUrl);
      if (!hasLegacy) continue;

      List<String> newIcons = [];
      if (deck.decklist.trim().isNotEmpty) {
        newIcons = await LimitlessIconsService.instance.autoDetectDeckIcons(deck.decklist);
      }
      if (newIcons.isEmpty && deck.name.trim().isNotEmpty) {
        newIcons = await LimitlessIconsService.instance.resolveIconsFromTitle(deck.name);
      }
      if (newIcons.isNotEmpty) {
        await StorageService.instance.saveDeck(
          deck.copyWith(iconUrls: newIcons, updatedAt: DateTime.now()),
        );
        anyUpdated = true;
      }
    }
    if (anyUpdated && mounted) {
      final refreshed = await StorageService.instance.getDecks();
      if (mounted) {
        setState(() => _decks = refreshed);
      }
    }
  }

  Future<void> _deleteDeck(DeckModel deck) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppTheme.darkBorder),
        ),
        title: const Text('Elimina Mazzo', style: TextStyle(color: AppTheme.textPrimary)),
        content: Text(
          'Sei sicuro di voler eliminare "${deck.name}"?',
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.lossRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await StorageService.instance.deleteDeck(deck.id);
      _loadDecks();
    }
  }

  void _copyDecklist(DeckModel deck) {
    if (deck.decklist.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Questo mazzo non contiene ancora una lista testuale.'),
          backgroundColor: AppTheme.drawYellow,
        ),
      );
      return;
    }

    Clipboard.setData(ClipboardData(text: deck.decklist));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Lista di "${deck.name}" copiata! Pronta per PTCG Live o app esterne.',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.winGreen,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openDeckDialog([DeckModel? existing]) async {
    final titleController = TextEditingController(text: existing?.name ?? '');
    final listController = TextEditingController(text: existing?.decklist ?? '');
    final formKey = GlobalKey<FormState>();

    final List<String?> slotUrls = [
      existing != null && existing.iconUrls.isNotEmpty ? existing.iconUrls[0] : null,
      existing != null && existing.iconUrls.length > 1 ? existing.iconUrls[1] : null,
    ];
    bool isDetectingIcons = false;
    Timer? autoDetectTimer;
    String lastDetectedText = existing?.decklist.trim() ?? '';

    await showModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: AppTheme.darkSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        side: BorderSide(color: AppTheme.darkBorder, width: 1.2),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            Future<void> runAutoDetect({bool overwriteExisting = false}) async {
              final rawList = listController.text.trim();
              if (rawList.isEmpty) return;
              if (!overwriteExisting && slotUrls[0] != null && slotUrls[1] != null) {
                return;
              }

              setModalState(() => isDetectingIcons = true);
              final detected = await LimitlessIconsService.instance.autoDetectDeckIcons(rawList);
              if (!modalContext.mounted) return;

              setModalState(() {
                isDetectingIcons = false;
                if (overwriteExisting) {
                  slotUrls[0] = detected.isNotEmpty ? detected[0] : null;
                  slotUrls[1] = detected.length > 1 ? detected[1] : null;
                } else {
                  if (slotUrls[0] == null && detected.isNotEmpty) {
                    slotUrls[0] = detected[0];
                  }
                  if (slotUrls[1] == null && detected.length > 1) {
                    slotUrls[1] = detected[1];
                  } else if (slotUrls[1] == null &&
                      slotUrls[0] != null &&
                      detected.isNotEmpty &&
                      detected[0] != slotUrls[0]) {
                    slotUrls[1] = detected[0];
                  }
                }
              });
            }

            Future<void> pickIconForSlot(int slotIndex) async {
              String? suggested;
              if (slotUrls[slotIndex] == null) {
                final extracted = TcgdexService.instance.extractKeyCardNames(listController.text);
                if (slotIndex < extracted.length) {
                  suggested = extracted[slotIndex];
                } else if (titleController.text.trim().isNotEmpty && slotIndex == 0) {
                  suggested = titleController.text.trim().split('/').first.trim();
                }
              }

              final chosenUrl = await CardIconPickerDialog.show(
                modalContext,
                slotIndex: slotIndex,
                initialQuery: suggested,
              );
              if (chosenUrl != null && modalContext.mounted) {
                setModalState(() {
                  slotUrls[slotIndex] = chosenUrl;
                });
              }
            }

            final activeIcons = slotUrls.whereType<String>().where((u) => u.isNotEmpty).toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 20,
              ),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 5,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: AppTheme.darkBorder,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          DeckIconsRow(
                            iconUrls: activeIcons,
                            height: 30,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              existing != null ? 'Modifica Mazzo' : 'Nuovo Mazzo',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Titolo mazzo
                      TextFormField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Titolo Mazzo *',
                          hintText: 'Es. Dragapult ex / Dusknoir',
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Inserisci un titolo per il mazzo';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Sezione 2 Slot Miniature (Auto-detect + Ricerca Manuale TCGdex)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.inputFill,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.darkBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.auto_awesome, size: 16, color: AppTheme.ultraBallGold),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Miniature Mazzo (max 2)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                                if (isDetectingIcons)
                                  const Row(
                                    children: [
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppTheme.ultraBallGold,
                                        ),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Rilevo...',
                                        style: TextStyle(fontSize: 11, color: AppTheme.ultraBallGold),
                                      ),
                                    ],
                                  )
                                else
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => runAutoDetect(overwriteExisting: true),
                                    icon: const Icon(Icons.refresh_rounded, size: 14, color: AppTheme.ultraBallGold),
                                    label: const Text(
                                      'Rileva da lista',
                                      style: TextStyle(fontSize: 11, color: AppTheme.ultraBallGold),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Tocca uno slot per cercare Pokémon o carte Strumento stile Limitless.',
                              style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildIconSlotTile(
                                    label: 'Slot 1 • Pokémon',
                                    imageUrl: slotUrls[0],
                                    onTap: () => pickIconForSlot(0),
                                    onClear: slotUrls[0] != null
                                        ? () => setModalState(() => slotUrls[0] = null)
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildIconSlotTile(
                                    label: 'Slot 2 • Chiave',
                                    imageUrl: slotUrls[1],
                                    onTap: () => pickIconForSlot(1),
                                    onClear: slotUrls[1] != null
                                        ? () => setModalState(() => slotUrls[1] = null)
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Header campo Lista con bottone incolla
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Lista Mazzo (Formato PTCG / Limitless)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.content_paste, size: 16),
                            label: const Text('Incolla', style: TextStyle(fontSize: 12)),
                            onPressed: () async {
                              final data = await Clipboard.getData(Clipboard.kTextPlain);
                              if (data?.text != null && data!.text!.isNotEmpty) {
                                listController.text = data.text!;
                                lastDetectedText = data.text!.trim();
                                await runAutoDetect(overwriteExisting: slotUrls[0] == null && slotUrls[1] == null);
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Campo testo decklist con rilevamento automatico su incolla
                      TextFormField(
                        controller: listController,
                        maxLines: 8,
                        minLines: 4,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: AppTheme.textPrimary,
                          height: 1.4,
                        ),
                        decoration: const InputDecoration(
                          hintText:
                              'Pokémon: 22\n4 Dragapult ex TWM 130\n4 Dreepy TWM 128\n\nTrainer: 28\n4 Crushing Hammer SVI 168\n4 Ultra Ball SVI 196',
                          alignLabelWithHint: true,
                        ),
                        onChanged: (value) {
                          final trimmed = value.trim();
                          if (trimmed == lastDetectedText) return;
                          autoDetectTimer?.cancel();
                          // Se viene incollata una lista multi-riga e gli slot sono vuoti, avvia auto-detect
                          if (trimmed.contains('\n') && (slotUrls[0] == null || slotUrls[1] == null)) {
                            autoDetectTimer = Timer(const Duration(milliseconds: 700), () {
                              lastDetectedText = trimmed;
                              runAutoDetect(overwriteExisting: false);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 18),

                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.ultraBallGold,
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          if (!formKey.currentState!.validate()) return;

                          final name = titleController.text.trim();
                          final list = listController.text.trim();
                          final iconsToSave = slotUrls
                              .whereType<String>()
                              .map((u) => u.trim())
                              .where((u) => u.isNotEmpty)
                              .take(2)
                              .toList();

                          final deck = DeckModel(
                            id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                            name: name,
                            decklist: list,
                            iconUrls: iconsToSave,
                            createdAt: existing?.createdAt,
                            updatedAt: DateTime.now(),
                          );

                          await StorageService.instance.saveDeck(deck);
                          if (ctx.mounted) Navigator.pop(ctx);
                          _loadDecks();
                        },
                        child: Text(
                          existing != null ? 'Salva Modifiche' : 'Aggiungi Mazzo',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    autoDetectTimer?.cancel();
  }

  Widget _buildIconSlotTile({
    required String label,
    required String? imageUrl,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.darkSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hasImage
                ? AppTheme.ultraBallGold.withValues(alpha: 0.65)
                : AppTheme.darkBorder,
          ),
        ),
        child: Row(
          children: [
            if (hasImage)
              LimitlessSpriteImage(
                url: imageUrl,
                height: 30,
                width: 34,
              )
            else
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                child: const Icon(Icons.add_photo_alternate_outlined, size: 20, color: AppTheme.ultraBallGold),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    hasImage ? 'Tocca per cambiare' : 'Cerca carta',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              InkWell(
                onTap: onClear,
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(2.0),
                  child: Icon(Icons.close, size: 15, color: AppTheme.textMuted),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('I Miei Mazzi'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.ultraBallGold, size: 28),
            tooltip: 'Aggiungi Mazzo',
            onPressed: () => _openDeckDialog(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        bottom: true,
        child: TcgPlaymatBackground(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _decks.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        MediaQuery.of(context).padding.bottom + 24,
                      ),
                      itemCount: _decks.length,
                      itemBuilder: (context, index) {
                        final deck = _decks[index];
                        return _buildDeckCard(deck);
                      },
                    ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.ultraBallGold.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.style_rounded,
                size: 56,
                color: AppTheme.ultraBallGold,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Nessun Mazzo Salvato',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Aggiungi i tuoi mazzi con titolo e decklist per rilevare automaticamente le miniature e selezionarli nei report!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.ultraBallGold,
                foregroundColor: const Color(0xFF0F172A),
              ),
              onPressed: () => _openDeckDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Aggiungi Primo Mazzo', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeckCard(DeckModel deck) {
    final hasDecklist = deck.decklist.trim().isNotEmpty;
    final totalCards = deck.totalCardsCount;
    final dateStr = DateFormat('dd/MM/yyyy').format(deck.createdAt);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            DeckIconsRow(
              iconUrls: deck.iconUrls,
              height: 30,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                deck.name,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Row(
            children: [
              Text(
                hasDecklist
                    ? (totalCards > 0 ? '$totalCards carte' : '${deck.linesCount} righe lista')
                    : 'Lista non inserita',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
              const SizedBox(width: 8),
              Text('• $dateStr', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ],
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.copy_rounded, color: AppTheme.ultraBallGold, size: 22),
          tooltip: 'Copia Lista Mazzo',
          onPressed: () => _copyDecklist(deck),
        ),
        childrenPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          const Divider(color: AppTheme.darkBorder),
          if (hasDecklist) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.inputFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.darkBorder),
              ),
              child: SelectableText(
                deck.decklist,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: AppTheme.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copia Lista'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.ultraBallGold,
                  side: const BorderSide(color: AppTheme.ultraBallGold),
                ),
                onPressed: () => _copyDecklist(deck),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Modifica'),
                onPressed: () => _openDeckDialog(deck),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppTheme.lossRedLight),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Elimina'),
                onPressed: () => _deleteDeck(deck),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
