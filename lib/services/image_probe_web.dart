import 'dart:async';
import 'package:web/web.dart' as web;

/// Verifica su Web tramite HTMLImageElement (immune ai blocchi CORS di fetch)
/// se uno sprite esterno (es. r2.limitlesstcg.net) esiste ed è caricabile.
Future<bool> probeImageUrlExists(String url) async {
  final completer = Completer<bool>();
  final img = web.HTMLImageElement();

  final timer = Timer(const Duration(seconds: 4), () {
    if (!completer.isCompleted) {
      completer.complete(false);
    }
  });

  img.onLoad.first.then((_) {
    timer.cancel();
    if (!completer.isCompleted) {
      completer.complete(img.naturalWidth > 0);
    }
  });

  img.onError.first.then((_) {
    timer.cancel();
    if (!completer.isCompleted) {
      completer.complete(false);
    }
  });

  img.src = url;
  return completer.future;
}
