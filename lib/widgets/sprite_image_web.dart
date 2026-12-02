import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Rendering sprite pixel-art trasparente su Flutter Web tramite <img> nativo
/// per evitare blocchi CORS su host esterni come r2.limitlesstcg.net.
Widget buildPlatformSpriteImage({
  required String url,
  required double height,
  double? width,
}) {
  final boxWidth = width ?? (height * 1.15);

  return SizedBox(
    width: boxWidth,
    height: height,
    child: HtmlElementView.fromTagName(
      key: ValueKey('sprite_${url}_${height}_$boxWidth'),
      tagName: 'img',
      onElementCreated: (Object element) {
        final img = element as web.HTMLImageElement;
        img.src = url;
        img.alt = 'Deck sprite';
        img.decoding = 'async';
        img.style.width = '100%';
        img.style.height = '100%';
        img.style.objectFit = 'contain';
        img.style.backgroundColor = 'transparent';
        img.style.pointerEvents = 'none';
        img.style.display = 'block';
        img.style.userSelect = 'none';
      },
    ),
  );
}
