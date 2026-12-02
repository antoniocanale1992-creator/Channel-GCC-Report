import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'sprite_image.dart';

/// Visualizza 1 o 2 miniature pixel-art trasparenti affiancate in orizzontale,
/// replicando esattamente la colonna mazzi delle tabelle di Limitless TCG.
/// Niente cerchi, niente cornici, niente sfondi.
class DeckIconsRow extends StatelessWidget {
  final List<String> iconUrls;
  final double height;

  const DeckIconsRow({
    super.key,
    required this.iconUrls,
    this.height = 28.0,
  });

  @override
  Widget build(BuildContext context) {
    final validUrls = iconUrls
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty && !u.contains('assets.tcgdex.net'))
        .take(2)
        .toList();

    if (validUrls.isEmpty) {
      return SizedBox(
        height: height,
        width: height,
        child: Center(
          child: Icon(
            Icons.catching_pokemon,
            size: height * 0.85,
            color: AppTheme.ultraBallGold.withValues(alpha: 0.75),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4.0,
      children: validUrls
          .map(
            (url) => LimitlessSpriteImage(
              url: url,
              height: height,
            ),
          )
          .toList(),
    );
  }
}
