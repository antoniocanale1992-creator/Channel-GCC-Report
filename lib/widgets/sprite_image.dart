import 'package:flutter/material.dart';
import 'sprite_image_stub.dart'
    if (dart.library.js_interop) 'sprite_image_web.dart';

/// Widget multi-piattaforma per visualizzare uno sprite trasparente stile Limitless TCG
class LimitlessSpriteImage extends StatelessWidget {
  final String url;
  final double height;
  final double? width;

  const LimitlessSpriteImage({
    super.key,
    required this.url,
    this.height = 28.0,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return buildPlatformSpriteImage(
      url: url,
      height: height,
      width: width,
    );
  }
}
