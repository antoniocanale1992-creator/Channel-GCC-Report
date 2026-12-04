import 'dart:async';
import 'package:flutter/material.dart';
import '../models/deck_model.dart';
import '../models/tournament_report.dart';
import '../services/tournament_coach_service.dart';
import '../theme/app_theme.dart';

/// Sezione compatta Gemini 2.5 Flash Coach AI integrata nell'accordion
/// di ciascun Local disputato (subito sotto "Da migliorare").
class TournamentAiCoachSection extends StatefulWidget {
  final TournamentReport report;
  final DeckModel? matchingDeck;
  final VoidCallback? onOpenAccountSettings;
  final ValueChanged<TournamentReport>? onAdviceSaved;

  const TournamentAiCoachSection({
    super.key,
    required this.report,
    this.matchingDeck,
    this.onOpenAccountSettings,
    this.onAdviceSaved,
  });

  @override
  State<TournamentAiCoachSection> createState() =>
      _TournamentAiCoachSectionState();
}

class _TournamentAiCoachSectionState extends State<TournamentAiCoachSection> {
  final TextEditingController _followUpController = TextEditingController();
  bool _isGenerating = false;
  bool _isSendingFollowUp = false;
  String? _statusMessage;
  bool _needsApiKey = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    TournamentCoachService.instance.refreshQuota();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _followUpController.dispose();
    super.dispose();
  }

  void _startCooldownCountdown(int seconds) {
    _cooldownTimer?.cancel();
    if (seconds <= 0) return;
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_cooldownSeconds > 1) {
          _cooldownSeconds -= 1;
        } else {
          _cooldownSeconds = 0;
          if (_statusMessage != null &&
              _statusMessage!.contains('secondi prima')) {
            _statusMessage = null;
          }
          timer.cancel();
        }
      });
    });
  }

  Future<void> _handleGenerate() async {
    setState(() {
      _isGenerating = true;
      _statusMessage = null;
      _needsApiKey = false;
    });

    final result = await TournamentCoachService.instance.generateAdvice(
      report: widget.report,
      matchingDeck: widget.matchingDeck,
    );

    if (!mounted) return;
    setState(() {
      _isGenerating = false;
      if (!result.success) {
        _statusMessage = result.errorMessage;
        _needsApiKey = result.needsApiKey;
      }
    });

    if (result.cooldownSeconds > 0) {
      _startCooldownCountdown(result.cooldownSeconds);
    } else if (result.success && result.advice != null) {
      _startCooldownCountdown(
        TournamentCoachService.cooldownDuration.inSeconds,
      );
      widget.onAdviceSaved?.call(
        widget.report.copyWith(aiAdvice: result.advice),
      );
    }
  }

  Future<void> _handleFollowUp() async {
    final question = _followUpController.text.trim();
    if (question.isEmpty) return;

    setState(() {
      _isSendingFollowUp = true;
      _statusMessage = null;
      _needsApiKey = false;
    });

    final result = await TournamentCoachService.instance.askFollowUp(
      report: widget.report,
      question: question,
      matchingDeck: widget.matchingDeck,
    );

    if (!mounted) return;
    setState(() {
      _isSendingFollowUp = false;
      if (result.success) {
        _followUpController.clear();
      } else {
        _statusMessage = result.errorMessage;
        _needsApiKey = result.needsApiKey;
      }
    });

    if (result.cooldownSeconds > 0) {
      _startCooldownCountdown(result.cooldownSeconds);
    } else if (result.success && result.advice != null) {
      _startCooldownCountdown(
        TournamentCoachService.cooldownDuration.inSeconds,
      );
      widget.onAdviceSaved?.call(
        widget.report.copyWith(aiAdvice: result.advice),
      );
    }
  }

  List<TextSpan> _parseBoldSpans(String line, TextStyle baseStyle) {
    final spans = <TextSpan>[];
    final parts = line.split('**');
    for (int i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      spans.add(
        TextSpan(
          text: parts[i],
          style: i.isOdd
              ? baseStyle.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                )
              : baseStyle,
        ),
      );
    }
    return spans;
  }

  Widget _buildFormattedAdvice(String text) {
    final baseStyle = TextStyle(
      fontSize: 12,
      height: 1.38,
      color: AppTheme.textPrimary,
    );
    final lines = text
        .split('\n')
        .map((l) => l.trimRight())
        .where((l) => l.isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((line) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 3.0),
          child: Text.rich(
            TextSpan(children: _parseBoldSpans(line, baseStyle)),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasAdvice = widget.report.aiAdvice.trim().isNotEmpty;

    return ValueListenableBuilder<AiQuotaStatus>(
      valueListenable: TournamentCoachService.instance.quotaNotifier,
      builder: (context, quota, _) {
        final limitReached = quota.isDailyLimitReached;
        final isBusy = _isGenerating || _isSendingFollowUp;
        final badgeColor = AppTheme.readableBadgeColor(
          limitReached ? AppTheme.lossRedLight : AppTheme.winGreenLight,
        );
        final warnColor = AppTheme.readableBadgeColor(AppTheme.drawYellowLight);

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.darkCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AppTheme.ultraBallGold.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Riga superiore: badge quota rimasta + pulsante compatto "Genera Consigli AI" / "Rigenera"
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: AppTheme.ultraBallGold,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Coach AI',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          limitReached
                              ? 'Limite gratuito giornaliero raggiunto'
                              : '${quota.remainingUser}/${quota.userLimit} rimaste oggi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: badgeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: limitReached
                          ? AppTheme.darkBorder
                          : AppTheme.ultraBallGold,
                      foregroundColor: limitReached
                          ? AppTheme.textMuted
                          : AppTheme.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: (isBusy || limitReached) ? null : _handleGenerate,
                    icon: _isGenerating
                        ? SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.onPrimary,
                            ),
                          )
                        : Icon(
                            hasAdvice
                                ? Icons.refresh_rounded
                                : Icons.psychology_alt_rounded,
                            size: 15,
                          ),
                    label: Text(
                      limitReached
                          ? 'Limite raggiunto'
                          : _isGenerating
                              ? 'Analisi...'
                              : hasAdvice
                                  ? 'Rigenera'
                                  : 'Genera Consigli AI',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),

              if (limitReached) ...[
                const SizedBox(height: 6),
                Text(
                  'Limite gratuito giornaliero raggiunto (${quota.userUsed}/${quota.userLimit} utente). Riprova domani.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.readableBadgeColor(AppTheme.lossRedLight),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],

              // Eventuale avviso cooldown / 429 / API Key
              if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: warnColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: warnColor.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 14, color: warnColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _cooldownSeconds > 0 &&
                                  _statusMessage!.contains('secondi prima')
                              ? 'Attendi $_cooldownSeconds s prima di una nuova richiesta.'
                              : _statusMessage!,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (_needsApiKey && widget.onOpenAccountSettings != null)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: widget.onOpenAccountSettings,
                          child: Text(
                            'Account',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ultraBallGold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],

              // Riquadro testo dedicato ai Consigli Sintetici + mini-barra follow-up
              if (hasAdvice) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppTheme.inputFill,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.darkBorder),
                  ),
                  child: _buildFormattedAdvice(widget.report.aiAdvice),
                ),
                const SizedBox(height: 7),

                // Mini-barra follow-up 1 riga
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 34,
                        child: TextField(
                          controller: _followUpController,
                          enabled: !isBusy && !limitReached,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) {
                            if (!isBusy && !limitReached) {
                              _handleFollowUp();
                            }
                          },
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textPrimary,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Chiedi un chiarimento sul mazzo...',
                            hintStyle: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textMuted,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            filled: true,
                            fillColor: AppTheme.inputFill,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: AppTheme.darkBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: AppTheme.darkBorder),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: limitReached
                              ? AppTheme.darkBorder
                              : AppTheme.ultraBallGold,
                          foregroundColor: limitReached
                              ? AppTheme.textMuted
                              : AppTheme.onPrimary,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        tooltip: 'Invia chiarimento',
                        onPressed:
                            (isBusy || limitReached) ? null : _handleFollowUp,
                        icon: _isSendingFollowUp
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 16),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
