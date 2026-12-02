import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Rendering sprite pixel-art trasparente su Mobile / Desktop / Test
Widget buildPlatformSpriteImage({
  required String url,
  required double height,
  double? width,
}) {
  final boxWidth = width ?? (height * 1.15);
  return SizedBox(
    width: boxWidth,
    height: height,
    child: Image.network(
      url,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
      errorBuilder: (context, error, stackTrace) {
        return Icon(
          Icons.catching_pokemon,
          size: height * 0.78,
          color: AppTheme.textMuted,
        );
      },
    ),
  );
}
