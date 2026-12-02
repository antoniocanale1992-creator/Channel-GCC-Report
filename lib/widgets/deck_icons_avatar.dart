import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'pokemon_tcg_badge.dart';

/// Avatar dedicato per le miniature di un mazzo Pokémon TCG (0, 1 o 2 icone).
/// Applica un ritaglio/zoom intelligente sulla finestra dell'illustrazione della carta
/// in modo che il Pokémon o lo Strumento risulti nitido e leggibile anche su schermi mobile.
class DeckIconsAvatar extends StatelessWidget {
  final List<String> iconUrls;
  final double size;
  final Color? borderColor;

  const DeckIconsAvatar({
    super.key,
    required this.iconUrls,
    this.size = 42.0,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final validUrls = iconUrls
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .take(2)
        .toList();

    // Fallback: nessuna icona associata -> Pokéball badge stilizzato
    if (validUrls.isEmpty) {
      return PokemonTcgBadge(size: size);
    }

    // Layout con 1 icona: singola miniatura circolare ben centrata (es. 42x42 px)
    if (validUrls.length == 1) {
      return SizedBox(
        width: size,
        height: size,
        child: CardArtworkCircle(
          imageUrl: validUrls.first,
          diameter: size,
          borderColor: AppTheme.ultraBallGold.withValues(alpha: 0.75),
          borderWidth: 1.6,
        ),
      );
    }

    // Layout con 2 icone (Stile Limitless TCG):
    // Due cerchi da ~34x34 px sovrapposti con bordo di separazione di 2 px del colore della card
    final double circleSize = (size * 0.81).clamp(26.0, 56.0);
    final double stepOffset = circleSize * 0.58;
    final double totalWidth = circleSize + stepOffset;

    return SizedBox(
      width: totalWidth,
      height: circleSize + 4,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Positioned(
            left: 0,
            child: CardArtworkCircle(
              imageUrl: validUrls[0],
              diameter: circleSize,
              borderColor: borderColor ?? AppTheme.darkCard,
              borderWidth: 2.0,
              accentRingColor: AppTheme.ultraBallGold.withValues(alpha: 0.55),
            ),
          ),
          Positioned(
            left: stepOffset,
            child: CardArtworkCircle(
              imageUrl: validUrls[1],
              diameter: circleSize,
              borderColor: borderColor ?? AppTheme.darkCard,
              borderWidth: 2.0,
              accentRingColor: AppTheme.ultraBallGold.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

/// Singola miniatura circolare con ritaglio e zoom mirato sull'artwork della carta Pokémon TCG.
class CardArtworkCircle extends StatelessWidget {
  final String imageUrl;
  final double diameter;
  final Color? borderColor;
  final double borderWidth;
  final Color? accentRingColor;
  final double artworkScale;

  const CardArtworkCircle({
    super.key,
    required this.imageUrl,
    this.diameter = 42.0,
    this.borderColor,
    this.borderWidth = 2.0,
    this.accentRingColor,
    this.artworkScale = 1.75,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.inputFill,
        border: Border.all(
          color: borderColor ?? AppTheme.darkCard,
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Container(
        decoration: accentRingColor != null
            ? BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: accentRingColor!, width: 1.0),
              )
            : null,
        child: ClipOval(
          child: Transform.scale(
            scale: artworkScale,
            alignment: const Alignment(0.0, -0.35),
            child: Image.network(
              imageUrl,
              fit: BoxFit.cover,
              alignment: const Alignment(0.0, -0.35),
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  color: AppTheme.inputFill,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: diameter * 0.35,
                    height: diameter * 0.35,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: AppTheme.ultraBallGold,
                    ),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return const _MiniPokeballFallback();
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Anteprima rettangolare con ritaglio/zoom sull'artwork per la griglia di ricerca manuale.
class CardArtworkPreviewBox extends StatelessWidget {
  final String imageUrl;
  final double artworkScale;

  const CardArtworkPreviewBox({
    super.key,
    required this.imageUrl,
    this.artworkScale = 1.65,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: AppTheme.inputFill,
        child: Transform.scale(
          scale: artworkScale,
          alignment: const Alignment(0.0, -0.35),
          child: Image.network(
            imageUrl,
            fit: BoxFit.cover,
            alignment: const Alignment(0.0, -0.35),
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.ultraBallGold,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return const Center(child: _MiniPokeballFallback());
            },
          ),
        ),
      ),
    );
  }
}

class _MiniPokeballFallback extends StatelessWidget {
  const _MiniPokeballFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.darkSurface,
      child: Column(
        children: [
          Expanded(child: Container(color: AppTheme.pokedexRed)),
          Container(
            height: 4,
            color: AppTheme.inputFill,
            alignment: Alignment.center,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
            ),
          ),
          Expanded(child: Container(color: const Color(0xFFE2E8F0))),
        ],
      ),
    );
  }
}
