import 'dart:convert';

import 'package:http/http.dart' as http;

/// Kitap kapağı: Google Books, bulunamazsa Open Library. Anahtar gerekmez;
/// yalnızca kitap adı ve yazarı gönderilir.
class CoverService {
  CoverService({http.Client? client, this.timeout = const Duration(seconds: 6)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const _maxBytes = 1500000;

  Future<List<int>?> fetch(String title, String author) async {
    for (final source in [_google, _openLibrary]) {
      try {
        final url = await source(title, author);
        if (url == null) continue;
        final r = await _client.get(url).timeout(timeout);
        final type = r.headers['content-type'] ?? '';
        // Çok küçük yanıtlar "kapak yok" yer tutucusudur.
        if (r.statusCode == 200 &&
            type.startsWith('image/') &&
            r.bodyBytes.length > 800 &&
            r.bodyBytes.length < _maxBytes) {
          return r.bodyBytes;
        }
      } catch (_) {
        // Sıradaki kaynak denenir.
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> _json(Uri uri) async {
    final r = await _client.get(uri).timeout(timeout);
    if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Uri?> _google(String title, String author) async {
    final data = await _json(Uri.https('www.googleapis.com',
        '/books/v1/volumes', {
      'q': 'intitle:$title${author.isEmpty ? '' : ' inauthor:$author'}',
      'maxResults': '5',
    }));
    for (final item in data['items'] as List? ?? const []) {
      final links = (item as Map)['volumeInfo']?['imageLinks'] as Map?;
      final url = links?['thumbnail'] as String?;
      if (url != null) {
        return Uri.parse(url.replaceFirst('http://', 'https://'));
      }
    }
    return null;
  }

  Future<Uri?> _openLibrary(String title, String author) async {
    final data = await _json(Uri.https('openlibrary.org', '/search.json', {
      'q': '$title $author'.trim(),
      'limit': '5',
      'fields': 'cover_i',
    }));
    for (final doc in data['docs'] as List? ?? const []) {
      final id = (doc as Map)['cover_i'];
      if (id is int) {
        return Uri.https('covers.openlibrary.org', '/b/id/$id-M.jpg');
      }
    }
    return null;
  }
}
