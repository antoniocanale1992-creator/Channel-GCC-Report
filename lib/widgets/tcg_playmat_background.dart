import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Sfondo dinamico adattivo alle 4 palette Energia Pokémon (Chiaro Limitless e Dark)
class TcgPlaymatBackground extends StatelessWidget {
  final Widget child;

  const TcgPlaymatBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final bg = AppTheme.darkBackground;
    final bgDeep = AppTheme.darkBackgroundDeep;
    final accent = AppTheme.ultraBallGold;
    final isLight = AppTheme.isLight;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isLight
              ? [bg, bgDeep, bg]
              : [bgDeep, bg, AppTheme.darkCard],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PlaymatTexturePainter(
                lineColor: accent.withValues(alpha: isLight ? 0.035 : 0.03),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _PlaymatTexturePainter extends CustomPainter {
  final Color lineColor;

  _PlaymatTexturePainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const double step = 48.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
    for (double x = 0; x < size.width + size.height * 2; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x - size.height, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PlaymatTexturePainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}
