import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/deck_model.dart';
import '../models/match_round.dart';
import '../models/tournament_report.dart';
import '../services/auth_service.dart';
import '../services/limitless_icons_service.dart';
import '../services/storage_service.dart';
import '../services/sync_service.dart';
import '../services/theme_controller.dart';
import '../services/tournament_coach_service.dart';
import '../theme/app_theme.dart';
import '../widgets/account_modal.dart';
import '../widgets/deck_icons_row.dart';
import '../widgets/export_data_dialog.dart';
import '../widgets/monthly_stats_card.dart';
import '../widgets/pokemon_tcg_badge.dart';
import '../widgets/privacy_policy_dialog.dart';
import '../widgets/tcg_playmat_background.dart';
import '../widgets/tournament_ai_coach_section.dart';
import 'deck_manager_screen.dart';
import 'location_manager_screen.dart';
import 'tournament_entry_screen.dart';

/// Schermata principale dello storico dei tornei Pokémon GCC salvati
class TournamentHistoryScreen extends StatefulWidget {
  const TournamentHistoryScreen({super.key});

  @override
  State<TournamentHistoryScreen> createState() => _TournamentHistoryScreenState();
}

class _TournamentHistoryScreenState extends State<TournamentHistoryScreen> {
  List<TournamentReport> _reports = [];
  List<DeckModel> _decks = [];
  int _decksCount = 0;
  int _locationsCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    AuthService.instance.init();
    SyncService.instance.dataVersionNotifier.addListener(_onDataChanged);
    _loadReports();
  }

  @override
  void dispose() {
    SyncService.instance.dataVersionNotifier.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) {
      _loadReports(showSpinner: false);
    }
  }

  Future<void> _loadReports({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() => _isLoading = true);
    }
    final reports = await StorageService.instance.getReports();
    final decks = await StorageService.instance.getDecks();
    final locations = await StorageService.instance.getLocations();
    if (mounted) {
      setState(() {
        _reports = reports;
        _decks = decks;
        _decksCount = decks.length;
        _locationsCount = locations.length;
        _isLoading = false;
      });
    }
    _migrateLegacyIconsInBackground(decks, reports);
    TournamentCoachService.instance.refreshQuota();
  }

  Future<void> _migrateLegacyIconsInBackground(
    List<DeckModel> decks,
    List<TournamentReport> reports,
  ) async {
    bool changed = false;
    for (final deck in decks) {
      if (deck.iconUrls.any(LimitlessIconsService.isLegacyCardUrl)) {
        var newIcons = deck.decklist.trim().isNotEmpty
            ? await LimitlessIconsService.instance.autoDetectDeckIcons(deck.decklist)
            : <String>[];
        if (newIcons.isEmpty) {
          newIcons = await LimitlessIconsService.instance.resolveIconsFromTitle(deck.name);
        }
        if (newIcons.isNotEmpty) {
          await StorageService.instance.saveDeck(
            deck.copyWith(iconUrls: newIcons, updatedAt: DateTime.now()),
          );
          changed = true;
        }
      }
    }

    final updatedDecks = changed ? await StorageService.instance.getDecks() : decks;
    for (final report in reports) {
      if (report.deckIconUrls.any(LimitlessIconsService.isLegacyCardUrl)) {
        List<String> replacement = [];
        for (final d in updatedDecks) {
          if (d.name.trim().toLowerCase() == report.deckUsed.trim().toLowerCase() &&
              d.iconUrls.isNotEmpty &&
              !d.iconUrls.any(LimitlessIconsService.isLegacyCardUrl)) {
            replacement = d.iconUrls;
            break;
          }
        }
        if (replacement.isEmpty && report.deckUsed.trim().isNotEmpty) {
          replacement = await LimitlessIconsService.instance.resolveIconsFromTitle(report.deckUsed);
        }
        if (replacement.isNotEmpty) {
          await StorageService.instance.saveReport(
            report.copyWith(deckIconUrls: replacement),
          );
          changed = true;
        }
      }
    }

    if (changed && mounted) {
      final freshReports = await StorageService.instance.getReports();
      final freshDecks = await StorageService.instance.getDecks();
      if (mounted) {
        setState(() {
          _reports = freshReports;
          _decks = freshDecks;
        });
      }
    }
  }

  DeckModel? _resolveMatchingDeckForReport(TournamentReport report) {
    final targetName = report.deckUsed.trim().toLowerCase();
    if (targetName.isEmpty) return null;
    for (final d in _decks) {
      if (d.name.trim().toLowerCase() == targetName) {
        return d;
      }
    }
    return null;
  }

  List<String> _resolveDeckIconsForReport(TournamentReport report) {
    final targetName = report.deckUsed.trim().toLowerCase();
    final hasLegacyReportIcons = report.deckIconUrls.any(LimitlessIconsService.isLegacyCardUrl);
    if (report.deckIconUrls.isNotEmpty && !hasLegacyReportIcons) {
      return report.deckIconUrls;
    }
    if (targetName.isNotEmpty) {
      for (final d in _decks) {
        if (d.name.trim().toLowerCase() == targetName &&
            d.iconUrls.isNotEmpty &&
            !d.iconUrls.any(LimitlessIconsService.isLegacyCardUrl)) {
          return d.iconUrls;
        }
      }
    }
    return const [];
  }

  Future<void> _openDeckManager() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DeckManagerScreen()),
    );
    _loadReports();
  }

  Future<void> _openLocationManager() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LocationManagerScreen()),
    );
    _loadReports();
  }

  Future<void> _deleteReport(TournamentReport report) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.darkSurface,
        title: Text('Elimina Report', style: TextStyle(color: AppTheme.textPrimary)),
        content: Text(
          'Sei sicuro di voler eliminare il report del ${DateFormat('dd/MM/yyyy').format(report.eventDate)} (${report.deckUsed})?',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.lossRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await StorageService.instance.deleteReport(report.id);
      _loadReports();
    }
  }

  Future<void> _openEntryScreen([TournamentReport? report]) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TournamentEntryScreen(existingReport: report),
      ),
    );
    _loadReports();
  }

  Widget _buildThemeDropdown() {
    return ValueListenableBuilder<AppThemePalette>(
      valueListenable: ThemeController.instance.paletteNotifier,
      builder: (context, palette, _) {
        return Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: AppTheme.inputFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.darkBorder, width: 1),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: palette.id,
              isDense: true,
              dropdownColor: AppTheme.darkSurface,
              borderRadius: BorderRadius.circular(12),
              icon: Icon(
                Icons.arrow_drop_down_rounded,
                size: 18,
                color: AppTheme.textSecondary,
              ),
              selectedItemBuilder: (context) {
                return ThemeController.availableThemes.map((t) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: t.dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        t.shortName,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  );
                }).toList();
              },
              items: ThemeController.availableThemes.map((t) {
                return DropdownMenuItem<String>(
                  value: t.id,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: t.dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        t.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (newThemeId) {
                if (newThemeId != null) {
                  ThemeController.instance.setTheme(newThemeId);
                }
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalTournaments = _reports.length;
    final totalWins = _reports.fold<int>(0, (sum, r) => sum + r.winsCount);
    final totalLosses = _reports.fold<int>(0, (sum, r) => sum + r.lossesCount);
    final totalDraws = _reports.fold<int>(0, (sum, r) => sum + r.drawsCount);
    final totalMatches = totalWins + totalLosses + totalDraws;
    final overallWinRate = totalMatches > 0
        ? ((totalWins / totalMatches) * 100).toStringAsFixed(0)
        : '0';

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 10,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PokemonTcgBadge(size: 24),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                'Channel GCC',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildThemeDropdown(),
          ],
        ),
        actions: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: Icon(Icons.download_rounded, size: 22, color: AppTheme.ultraBallGold),
            tooltip: 'Esporta Dati',
            onPressed: () => ExportDataDialog.show(context, onDataRestored: _loadReports),
          ),
          ValueListenableBuilder(
            valueListenable: AuthService.instance.currentUserNotifier,
            builder: (context, user, _) {
              final isAuth = user != null && !user.isAnonymous;
              return IconButton(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                icon: isAuth
                    ? CircleAvatar(
                        radius: 12,
                        backgroundColor: AppTheme.ultraBallGold,
                        child: Text(
                          user.displayName.isNotEmpty ? user.displayName[0].toUpperCase() : 'A',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.onPrimary,
                          ),
                        ),
                      )
                    : Icon(Icons.cloud_outlined, size: 21, color: AppTheme.textSecondary),
                tooltip: isAuth ? 'Account: ${user.displayName}' : 'Accedi & Cloud Sync',
                onPressed: () => AccountModal.show(context, onStateChanged: _loadReports),
              );
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: Icon(Icons.add_circle_outline_rounded, size: 26, color: AppTheme.ultraBallGold),
            tooltip: 'Nuovo Report',
            onPressed: () => _openEntryScreen(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: TcgPlaymatBackground(
        child: SafeArea(
          bottom: true,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _reports.isEmpty
                  ? _buildEmptyState()
                  : RefreshIndicator(
                      onRefresh: _loadReports,
                      child: ListView(
                        padding: EdgeInsets.only(
                          left: 14,
                          right: 14,
                          top: 10,
                          bottom: MediaQuery.of(context).padding.bottom + 32,
                        ),
                        children: [
                          // Azioni Rapide: Mazzi & Location
                          _buildQuickActionsBar(),
                          const SizedBox(height: 10),

                          // Riepilogo Statistiche Mensili filtrabile (< Mese Anno >)
                          MonthlyStatsCard(
                            reports: _reports,
                            savedDecks: _decks,
                            onTapDetails: () => _showDeckStatsModal(context),
                          ),
                          const SizedBox(height: 10),

                          // Riepilogo Carriera Globale compatto
                          _buildAggregateStatsCard(
                            totalTournaments: totalTournaments,
                            totalWins: totalWins,
                            totalLosses: totalLosses,
                            totalDraws: totalDraws,
                            winRate: overallWinRate,
                          ),
                          const SizedBox(height: 14),

                          // Intestazione Tornei Disputati
                          Row(
                            children: [
                              Text(
                                'Tornei Disputati',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: AppTheme.inputFill,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.darkBorder),
                                ),
                                child: Text(
                                  '${_reports.length}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Elenco compatto e sottile ad alta densità verticale
                          Container(
                            decoration: BoxDecoration(
                              color: AppTheme.darkCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.darkBorder, width: 1.1),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (int i = 0; i < _reports.length; i++) ...[
                                  if (i > 0)
                                    Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: AppTheme.darkBorder,
                                    ),
                                  _CompactReportItem(
                                    key: ValueKey('compact_report_${_reports[i].id}'),
                                    report: _reports[i],
                                    deckIcons: _resolveDeckIconsForReport(_reports[i]),
                                    matchingDeck: _resolveMatchingDeckForReport(_reports[i]),
                                    onOpenAccountSettings: () => AccountModal.show(
                                      context,
                                      onStateChanged: () => _loadReports(showSpinner: false),
                                    ),
                                    onEdit: () => _openEntryScreen(_reports[i]),
                                    onDelete: () => _deleteReport(_reports[i]),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          // Footer richiesto con Privacy & Note Legali
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 22.0),
                            child: Center(
                              child: Column(
                                children: [
                                  Text(
                                    'Powered By Antonio Canale - BETA',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textMuted,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () => PrivacyPolicyDialog.show(context),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        14,
        MediaQuery.of(context).padding.bottom + 36,
      ),
      child: Column(
        children: [
          _buildQuickActionsBar(),
          const SizedBox(height: 10),
          MonthlyStatsCard(reports: _reports, savedDecks: _decks),
          const SizedBox(height: 36),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.ultraBallGold.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.folder_open_rounded,
                      size: 52,
                      color: AppTheme.ultraBallGold,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Nessun Torneo Registrato',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Compila la schermata di inserimento per salvare il tuo primo report di un torneo Local in fumetteria!',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton.icon(
                    onPressed: () => _openEntryScreen(),
                    icon: const Icon(Icons.add),
                    label: const Text('Compila Nuovo Report', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 32),
                  Center(
                    child: Column(
                      children: [
                        Text(
                          'Powered By Antonio Canale - BETA',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textMuted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => PrivacyPolicyDialog.show(context),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsBar() {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: _openDeckManager,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.darkCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.darkBorder, width: 1.1),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.ultraBallGold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.style_rounded, color: AppTheme.ultraBallGold, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mazzi',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '$_decksCount ${_decksCount == 1 ? 'mazzo' : 'mazzi'}',
                          style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: _openLocationManager,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.darkCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.darkBorder, width: 1.1),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.pokedexRed.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.storefront_rounded, color: AppTheme.pokedexRed, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Location',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '$_locationsCount ${_locationsCount == 1 ? 'sede' : 'sedi'}',
                          style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showDeckStatsModal(BuildContext context) {
    if (_reports.isEmpty) return;

    final Map<String, _DeckAggregateStats> statsMap = {};
    for (final report in _reports) {
      final deck = report.deckUsed.trim().isNotEmpty
          ? report.deckUsed.trim()
          : 'Mazzo non specificato';

      final stat = statsMap.putIfAbsent(
        deck,
        () => _DeckAggregateStats(deckName: deck),
      );
      stat.count++;
      stat.wins += report.winsCount;
      stat.losses += report.lossesCount;
      stat.draws += report.drawsCount;
    }

    final sortedStats = statsMap.values.toList()
      ..sort((a, b) {
        final cmp = b.count.compareTo(a.count);
        if (cmp != 0) return cmp;
        return b.winRate.compareTo(a.winRate);
      });

    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: AppTheme.darkSurface,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: AppTheme.darkBorder, width: 1.5),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20.0,
                right: 20.0,
                top: 12.0,
                bottom: MediaQuery.of(ctx).padding.bottom + 20.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.ultraBallGold.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.pie_chart_rounded,
                          color: AppTheme.ultraBallGold,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mazzi Utilizzati nei Tornei',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              '${_reports.length} tornei registrati in totale',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Divider(color: AppTheme.darkBorder, height: 1),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: sortedStats.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, index) {
                        final item = sortedStats[index];
                        final usagePercent = (item.count / _reports.length) * 100;
                        final wrColor = AppTheme.readableBadgeColor(
                          TournamentReport.getWinRateColor(item.winRate),
                        );

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.darkCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.darkBorder,
                              width: 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.deckName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.ultraBallGold.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppTheme.ultraBallGold.withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Text(
                                      '${item.count} ${item.count == 1 ? 'torneo' : 'tornei'} (${usagePercent.toStringAsFixed(1)}%)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.ultraBallGold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: usagePercent / 100,
                                  minHeight: 6,
                                  backgroundColor: AppTheme.inputFill,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppTheme.ultraBallGold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    'Record: ${item.wins}-${item.losses}-${item.draws}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Win Rate: ${item.winRate.toStringAsFixed(0)}%',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: wrColor,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAggregateStatsCard({
    required int totalTournaments,
    required int totalWins,
    required int totalLosses,
    required int totalDraws,
    required String winRate,
  }) {
    final wrDouble = double.tryParse(winRate) ?? 0.0;
    final wrColor = AppTheme.readableBadgeColor(
      TournamentReport.getWinRateColor(wrDouble),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.query_stats, color: AppTheme.ultraBallGold, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Carriera: $totalTournaments tornei • $totalWins-$totalLosses-$totalDraws',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: wrColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: wrColor.withValues(alpha: 0.45)),
              ),
              child: Text(
                'WR $winRate%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: wrColor,
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              onTap: _reports.isEmpty ? null : () => _showDeckStatsModal(context),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.pie_chart_rounded, size: 15, color: AppTheme.ultraBallGold),
                    const SizedBox(width: 3),
                    Text(
                      'Mazzi',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ultraBallGold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Riga compatta e sottile per l'elenco "Tornei Disputati" ad alta densità verticale.
/// Tap sulla riga apre/chiude i dettagli del torneo (match, considerazioni e azioni Modifica/Elimina).
class _CompactReportItem extends StatefulWidget {
  final TournamentReport report;
  final List<String> deckIcons;
  final DeckModel? matchingDeck;
  final VoidCallback? onOpenAccountSettings;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CompactReportItem({
    super.key,
    required this.report,
    required this.deckIcons,
    this.matchingDeck,
    this.onOpenAccountSettings,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_CompactReportItem> createState() => _CompactReportItemState();
}

class _CompactReportItemState extends State<_CompactReportItem> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final shortDate = DateFormat('dd/MM', 'it_IT').format(report.eventDate);
    final locationPart = report.location.isNotEmpty ? ' • ${report.location}' : '';
    final scoreColor = AppTheme.readableBadgeColor(report.scoreColor);
    final compactScore = report.isScoreManual
        ? report.finalScoreDisplay
        : '${report.winsCount}-${report.lossesCount}-${report.drawsCount}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => setState(() => _isExpanded = !_isExpanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // A SINISTRA: DeckIconsRow (24px) + titolo/local + data compatta gg/mm
                DeckIconsRow(
                  iconUrls: widget.deckIcons,
                  height: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        report.deckUsed.isNotEmpty ? report.deckUsed : 'Mazzo non specificato',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: AppTheme.textPrimary,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 1.5),
                      Text(
                        '$shortDate • ${report.eventType}$locationPart',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // A DESTRA: badge posizione/top (opzionale) + pillola compatta record
                if (report.relativePlacementDisplay.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: report.isTop8
                          ? AppTheme.readableBadgeColor(AppTheme.winGreenLight).withValues(alpha: 0.14)
                          : AppTheme.inputFill,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: report.isTop8
                            ? AppTheme.readableBadgeColor(AppTheme.winGreenLight).withValues(alpha: 0.45)
                            : AppTheme.darkBorder,
                      ),
                    ),
                    child: Text(
                      report.relativePlacementDisplay,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: report.isTop8
                            ? AppTheme.readableBadgeColor(AppTheme.winGreenLight)
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: scoreColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: scoreColor.withValues(alpha: 0.55),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    compactScore,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: scoreColor,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  _isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppTheme.textMuted,
                ),
              ],
            ),
          ),
        ),

        // Sezione espandibile con tutti i dettagli, dropdown considerazioni e azioni Modifica/Elimina
        if (_isExpanded)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: AppTheme.inputFill.withValues(alpha: 0.55),
              border: Border(
                top: BorderSide(color: AppTheme.darkBorder.withValues(alpha: 0.6)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (report.relativePlacementDisplay.isNotEmpty) ...[
                      Icon(Icons.emoji_events, size: 15, color: AppTheme.ultraBallGold),
                      const SizedBox(width: 4),
                      Text(
                        'Pos: ${report.relativePlacementDisplay}',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppTheme.textPrimary),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (report.pointsEarned.isNotEmpty) ...[
                      Icon(Icons.stars, size: 15, color: AppTheme.ultraBallGold),
                      const SizedBox(width: 4),
                      Text(
                        report.pointsEarned,
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppTheme.textPrimary),
                      ),
                      const SizedBox(width: 10),
                    ],
                    const Spacer(),
                    Text(
                      '${DateFormat('dd/MM/yyyy').format(report.eventDate)} • WR ${report.winRateDisplay}',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
                if (report.rounds.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Partite disputate:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  ...report.rounds.map((round) => _RoundHistoryItem(round: round)),
                ],
                if (report.whatWorked.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.winGreen.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.winGreen.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ha funzionato:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                            color: AppTheme.readableBadgeColor(AppTheme.winGreenLight),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          report.whatWorked,
                          style: TextStyle(fontSize: 12.5, color: AppTheme.textPrimary),
                        ),
                      ],
                    ),
                  ),
                ],
                if (report.toImprove.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.lossRed.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.lossRed.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Da migliorare:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                            color: AppTheme.readableBadgeColor(AppTheme.lossRedLight),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          report.toImprove,
                          style: TextStyle(fontSize: 12.5, color: AppTheme.textPrimary),
                        ),
                      ],
                    ),
                  ),
                ],
                TournamentAiCoachSection(
                  report: report,
                  matchingDeck: widget.matchingDeck,
                  onOpenAccountSettings: widget.onOpenAccountSettings,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.edit, size: 15),
                      label: const Text('Modifica', style: TextStyle(fontSize: 12)),
                      onPressed: widget.onEdit,
                    ),
                    const SizedBox(width: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.readableBadgeColor(AppTheme.lossRedLight),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 15),
                      label: const Text('Elimina', style: TextStyle(fontSize: 12)),
                      onPressed: widget.onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DeckAggregateStats {
  final String deckName;
  int count = 0;
  int wins = 0;
  int losses = 0;
  int draws = 0;

  _DeckAggregateStats({required this.deckName});

  double get winRate {
    final total = wins + losses + draws;
    if (total == 0) return 0.0;
    return (wins / total) * 100;
  }
}

/// Elemento per la visualizzazione di un singolo turno nello storico con dropdown per le considerazioni
class _RoundHistoryItem extends StatefulWidget {
  final MatchRound round;

  const _RoundHistoryItem({required this.round});

  @override
  State<_RoundHistoryItem> createState() => _RoundHistoryItemState();
}

class _RoundHistoryItemState extends State<_RoundHistoryItem> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final round = widget.round;
    Color outcomeColor = AppTheme.textSecondary;
    if (round.outcome == MatchOutcome.win) {
      outcomeColor = AppTheme.readableBadgeColor(AppTheme.winGreenLight);
    }
    if (round.outcome == MatchOutcome.loss) {
      outcomeColor = AppTheme.readableBadgeColor(AppTheme.lossRedLight);
    }
    if (round.outcome == MatchOutcome.draw) {
      outcomeColor = AppTheme.readableBadgeColor(AppTheme.drawYellowLight);
    }

    final hasConsiderations = round.considerations.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: hasConsiderations
                ? () {
                    setState(() {
                      _isExpanded = !_isExpanded;
                    });
                  }
                : null,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5, horizontal: 2.0),
              child: Row(
                children: [
                  Text(
                    'T${round.roundNumber}: vs ',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            round.opponentDeck.isNotEmpty ? round.opponentDeck : '(Mazzo non indicato)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasConsiderations) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppTheme.ultraBallGold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppTheme.ultraBallGold.withValues(alpha: 0.4),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 11,
                                  color: AppTheme.ultraBallGold,
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  _isExpanded ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                                  size: 14,
                                  color: AppTheme.ultraBallGold,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: outcomeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: outcomeColor, width: 1),
                    ),
                    child: Text(
                      round.outcome.code,
                      style: TextStyle(color: outcomeColor, fontWeight: FontWeight.bold, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (hasConsiderations && _isExpanded)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(top: 4, bottom: 4, left: 14, right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.darkCard,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.ultraBallGold.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 13,
                      color: AppTheme.ultraBallGold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      round.considerations,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
