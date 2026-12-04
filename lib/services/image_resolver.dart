import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Finds a photo for articles whose feed has none, from the page's
/// og:image / twitter:image tag. Only the start of the page is read.
class ImageResolver {
  ImageResolver({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final _cache = <String, Future<Uri?>>{};
  int _running = 0;
  final _waiting = <Completer<void>>[];

  Future<Uri?> imageFor(Uri article) => _cache.putIfAbsent(article.toString(), () => _resolve(article));

  Future<Uri?> _resolve(Uri article) async {
    if (_running >= 4) {
      final c = Completer<void>();
      _waiting.add(c);
      await c.future;
    }
    _running++;
    try {
      final req = http.Request('GET', article)..headers['User-Agent'] = 'Mozilla/5.0 (SmartAF)';
      final res = await _client.send(req).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final head = StringBuffer();
      await for (final chunk in res.stream.transform(const Utf8Decoder(allowMalformed: true))) {
        head.write(chunk);
        if (head.length > 150000 || head.toString().contains('</head>')) break;
      }
      final url = metaImage(head.toString());
      return url == null ? null : article.resolve(url);
    } catch (_) {
      return null;
    } finally {
      _running--;
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete();
    }
  }
}

final _meta = RegExp(r'<meta\b[^>]*>', caseSensitive: false);
final _attr = RegExp(r'''(\w[\w:-]*)\s*=\s*("([^"]*)"|'([^']*)')''');

/// The og:image (or twitter:image) URL in [html], if any.
String? metaImage(String html) {
  String? twitter;
  for (final tag in _meta.allMatches(html)) {
    final attrs = <String, String>{
      for (final a in _attr.allMatches(tag[0]!)) a[1]!.toLowerCase(): (a[3] ?? a[4] ?? ''),
    };
    final key = attrs['property'] ?? attrs['name'] ?? '';
    final content = attrs['content']?.replaceAll('&amp;', '&');
    if (content == null || content.isEmpty) continue;
    if (key == 'og:image' || key == 'og:image:url' || key == 'og:image:secure_url') return content;
    if (key == 'twitter:image' || key == 'twitter:image:src') twitter ??= content;
  }
  return twitter;
}
