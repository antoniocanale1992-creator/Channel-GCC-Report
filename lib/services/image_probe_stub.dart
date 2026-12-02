import 'package:http/http.dart' as http;

/// Verifica su Mobile / VM se un URL immagine risponde HTTP 200.
Future<bool> probeImageUrlExists(String url) async {
  try {
    final res = await http
        .head(Uri.parse(url))
        .timeout(const Duration(seconds: 4));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}
