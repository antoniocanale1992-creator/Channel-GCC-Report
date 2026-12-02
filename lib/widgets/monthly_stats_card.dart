import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/deck_model.dart';
import '../models/tournament_report.dart';
import '../services/limitless_icons_service.dart';
import '../theme/app_theme.dart';
import 'deck_icons_row.dart';

/// Widget compatto per il riepilogo delle Statistiche Mensili nella Home Page
/// con navigazione < Mese Anno > sui mesi contenenti tornei + mese corrente.
class MonthlyStatsCard extends StatefulWidget {
  final List<TournamentReport> reports;
  final List<DeckModel> savedDecks;
  final VoidCallback? onTapDetails;

  const MonthlyStatsCard({
    super.key,
    required this.reports,
    this.savedDecks = const [],
    this.onTapDetails,
  });

  @override
  State<MonthlyStatsCard> createState() => _MonthlyStatsCardState();
}

class _MonthlyStatsCardState extends State<MonthlyStatsCard> {
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  /// Restituisce la lista ordinata dei mesi disponibili (tutti i mesi con tornei + mese corrente)
  List<DateTime> _availableMonths() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final Set<String> keys = {'${currentMonth.year}-${currentMonth.month}'};
    final List<DateTime> months = [currentMonth];

    for (final r in widget.reports) {
      final m = DateTime(r.eventDate.year, r.eventDate.month);
      final key = '${m.year}-${m.month}';
      if (keys.add(key)) {
        months.add(m);
      }
    }

    months.sort((a, b) => a.compareTo(b));
    return months;
  }

  List<String> _resolveDeckIcons(String deckName, TournamentReport sampleReport) {
    final cleanName = deckName.trim().toLowerCase();
    if (cleanName.isNotEmpty) {
      for (final d in widget.savedDecks) {
        if (d.name.trim().toLowerCase() == cleanName &&
            d.iconUrls.isNotEmpty &&
            !d.iconUrls.any(LimitlessIconsService.isLegacyCardUrl)) {
          return d.iconUrls;
        }
      }
    }
    if (sampleReport.deckIconUrls.isNotEmpty &&
        !sampleReport.deckIconUrls.any(LimitlessIconsService.isLegacyCardUrl)) {
      return sampleReport.deckIconUrls;
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final months = _availableMonths();
    int currentIdx = months.indexWhere(
      (m) => m.year == _selectedMonth.year && m.month == _selectedMonth.month,
    );
    if (currentIdx == -1) {
      currentIdx = months.length - 1;
      _selectedMonth = months[currentIdx];
    }

    final canPrev = currentIdx > 0;
    final canNext = currentIdx < months.length - 1;

    final monthReports = widget.reports
        .where((r) =>
            r.eventDate.year == _selectedMonth.year &&
            r.eventDate.month == _selectedMonth.month)
        .toList();

    final wins = monthReports.fold<int>(0, (s, r) => s + r.winsCount);
    final losses = monthReports.fold<int>(0, (s, r) => s + r.lossesCount);
    final draws = monthReports.fold<int>(0, (s, r) => s + r.drawsCount);
    final totalGames = wins + losses + draws;
    final winRate = totalGames > 0 ? (wins / totalGames) * 100 : 0.0;
    final wrColor = AppTheme.readableBadgeColor(
      TournamentReport.getWinRateColor(winRate),
    );

    // Calcola il Mazzo Top del mese (più giocato, poi miglior win rate)
    _MonthlyTopDeck? topDeck;
    if (monthReports.isNotEmpty) {
      final Map<String, _MonthlyTopDeck> byDeck = {};
      for (final r in monthReports) {
        final name = r.deckUsed.trim().isNotEmpty ? r.deckUsed.trim() : 'Mazzo N/D';
        final entry = byDeck.putIfAbsent(
          name,
          () => _MonthlyTopDeck(name: name, sampleReport: r),
        );
        entry.tournaments++;
        entry.wins += r.winsCount;
        entry.losses += r.lossesCount;
        entry.draws += r.drawsCount;
      }
      final list = byDeck.values.toList()
        ..sort((a, b) {
          final cmp = b.tournaments.compareTo(a.tournaments);
          if (cmp != 0) return cmp;
          return b.winRate.compareTo(a.winRate);
        });
      topDeck = list.first;
    }

    final rawMonthLabel = DateFormat('MMMM yyyy', 'it_IT').format(_selectedMonth);
    final monthLabel = rawMonthLabel[0].toUpperCase() + rawMonthLabel.substring(1);

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: widget.onTapDetails,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Intestazione con selettore < Mese Anno >
              Row(
                children: [
                  Icon(
                    Icons.calendar_month_rounded,
                    color: AppTheme.ultraBallGold,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Statistiche Mensili',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.inputFill,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.darkBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: canPrev
                              ? () => setState(() => _selectedMonth = months[currentIdx - 1])
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                              color: canPrev ? AppTheme.textPrimary : AppTheme.textMuted.withValues(alpha: 0.4),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            monthLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: canNext
                              ? () => setState(() => _selectedMonth = months[currentIdx + 1])
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: canNext ? AppTheme.textPrimary : AppTheme.textMuted.withValues(alpha: 0.4),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Griglia compatta 3 metriche + Mazzo Top
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCell(
                      label: 'Tornei',
                      value: '${monthReports.length}',
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  _verticalDivider(),
                  Expanded(
                    flex: 2,
                    child: _buildMetricCell(
                      label: 'Record V-S-P',
                      value: '$wins-$losses-$draws',
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  _verticalDivider(),
                  Expanded(
                    child: _buildMetricCell(
                      label: 'Win Rate',
                      value: '${winRate.toStringAsFixed(0)}%',
                      color: wrColor,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppTheme.inputFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.darkBorder),
                ),
                child: topDeck == null
                    ? Row(
                        children: [
                          Icon(Icons.style_outlined, size: 16, color: AppTheme.textMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Nessun torneo registrato in questo mese',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Text(
                            'Top Mazzo:',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          DeckIconsRow(
                            iconUrls: _resolveDeckIcons(topDeck.name, topDeck.sampleReport),
                            height: 22,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              topDeck.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${topDeck.wins}-${topDeck.losses}-${topDeck.draws} (${topDeck.winRate.toStringAsFixed(0)}%)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ultraBallGold,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _verticalDivider() {
    return Container(
      height: 28,
      width: 1,
      color: AppTheme.darkBorder,
    );
  }

  Widget _buildMetricCell({
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _MonthlyTopDeck {
  final String name;
  final TournamentReport sampleReport;
  int tournaments = 0;
  int wins = 0;
  int losses = 0;
  int draws = 0;

  _MonthlyTopDeck({
    required this.name,
    required this.sampleReport,
  });

  double get winRate {
    final total = wins + losses + draws;
    if (total == 0) return 0.0;
    return (wins / total) * 100;
  }
}
