import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ResearchResult {
  const ResearchResult(this.source, this.summary);
  final Source source;
  final String summary;
}

/// Anahtar gerektirmeyen açık kaynaklarda arama: Türkçe ve İngilizce
/// Vikipedi ile DuckDuckGo anlık yanıtları. Genel bir web araması DEĞİLDİR.
class ResearchService {
  ResearchService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static const _headers = {
    'user-agent': 'MAMIAsistan/1.0 (kisisel asistan uygulamasi)'
  };

  Future<List<ResearchResult>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    var failures = 0;
    Future<List<ResearchResult>> guard(Future<List<ResearchResult>> f) =>
        f.catchError((Object _) {
          failures++;
          return <ResearchResult>[];
        });

    final lists = await Future.wait([
      guard(_wikipedia('tr', q)),
      guard(_duckDuckGo(q)),
    ]);
    var results = [...lists[0], ...lists[1]];
    if (results.length < 2) {
      results = [...results, ...await guard(_wikipedia('en', q))];
    }
    if (results.isEmpty && failures > 0) {
      throw const ResearchException(
          'Araştırma kaynaklarına ulaşılamadı. İnternet bağlantınızı kontrol edin.');
    }
    return results;
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final r = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw ResearchException('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  Future<List<ResearchResult>> _wikipedia(String lang, String q) async {
    final data = await _get(Uri.https('$lang.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'format': 'json',
      'generator': 'search',
      'gsrsearch': q,
      'gsrlimit': '4',
      'prop': 'extracts|info',
      'exintro': '1',
      'explaintext': '1',
      'exchars': '900',
      'exlimit': 'max',
      'inprop': 'url',
    }));
    final pages =
        ((data['query'] as Map?)?['pages'] as Map?)?.values.toList() ?? [];
    pages.sort((a, b) =>
        ((a as Map)['index'] as int).compareTo((b as Map)['index'] as int));
    return [
      for (final p in pages.cast<Map<String, dynamic>>())
        if ((p['extract'] as String? ?? '').isNotEmpty)
          ResearchResult(
              Source('${p['title']} — Vikipedi ($lang)', p['fullurl'] as String),
              p['extract'] as String)
    ];
  }

  Future<List<ResearchResult>> _duckDuckGo(String q) async {
    final data = await _get(Uri.https('api.duckduckgo.com', '/', {
      'q': q,
      'format': 'json',
      'no_html': '1',
      'skip_disambig': '1',
    }));
    final text = data['AbstractText'] as String? ?? '';
    final url = data['AbstractURL'] as String? ?? '';
    if (text.isEmpty || url.isEmpty) return const [];
    return [
      ResearchResult(
          Source('${data['Heading']} — ${data['AbstractSource']}', url), text)
    ];
  }
}

class ResearchException implements Exception {
  const ResearchException(this.message);
  final String message;
  @override
  String toString() => message;
}
