import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'turkish.dart';

class ResearchResult {
  const ResearchResult(this.source, this.summary);
  final Source source;
  final String summary;
}

final _fresh = RegExp(r'(^| )(haber|haberler|haberleri|güncel|son dakika|son durum|'
    r'bugün|bugünkü|dün|bu hafta|bu yıl|fiyat\w*|kaç (tl|lira|dolar)|dolar|euro|'
    r'altın|maç\w*|skor\w*|seçim\w*|deprem\w*|kazandı|açıklandı|20[2-9]\d)( |$)');
final _lookup = RegExp(r'(^| )(araştır\w*|internette\w*|kimdir|kim|nedir|nerede|'
    r'nereli|ne zaman|hangi|kaç (yaşında|yılında|kişi|nüfus\w*)|nüfusu|başkenti|'
    r'hakkında|bilgi ver)( |$)');
final _personal = RegExp(r'(^| )(ben|benim|bana ait|görev\w*|hatırlat\w*|not\w*|'
    r'adım|sen|senin|sana|mami|bu dosya\w*)( |$)');

String _plain(String text) => trLower(text)
    .replaceAll(RegExp(r'[^a-zçğıöşü0-9]+'), ' ')
    .trim();

/// Soru güncel veya dış bilgi istiyorsa yanıttan önce internete bakılır.
/// Kişisel istekler arama motorlarına GÖNDERİLMEZ.
bool needsResearch(String text) {
  final t = _plain(text);
  if (t.length < 6 || t.length > 200 || _personal.hasMatch(t)) return false;
  return _fresh.hasMatch(t) || _lookup.hasMatch(t);
}

bool isNewsQuery(String text) => _fresh.hasMatch(_plain(text));

/// "internette Ankara'nın nüfusunu araştır" → "ankara nın nüfusunu".
String searchQuery(String text) {
  final q = _plain(text)
      .replaceAll(
          RegExp(r'(^| )(lütfen|bana|araştır\w*|internette\w*|internetten|'
              r'hakkında|bilgi ver|detaylı|ayrıntılı|söyle|anlat|bak)(?= |$)'),
          ' ')
      .replaceAll(RegExp(r' +'), ' ')
      .trim();
  return q.isEmpty ? _plain(text) : q;
}

/// Anahtar gerektirmeyen açık kaynaklarda arama: Türkçe ve İngilizce
/// Vikipedi, DuckDuckGo anlık yanıtları ve güncel sorularda Google Haberler
/// başlıkları. Genel bir web araması DEĞİLDİR.
class ResearchService {
  ResearchService(
      {http.Client? client, this.timeout = const Duration(seconds: 2)})
      : _client = client ?? http.Client();

  /// Yavaş kaynak yanıtı geciktirmesin.
  final Duration timeout;
  final http.Client _client;

  static const _headers = {
    'user-agent': 'MAMIAsistan/1.0 (kisisel asistan uygulamasi)'
  };

  /// [quick]: yanıtı bekletmemek için ikinci tur (İngilizce Vikipedi) atlanır.
  Future<List<ResearchResult>> search(String query,
      {bool quick = false}) async {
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
      if (isNewsQuery(q)) guard(_news(q)),
    ]);
    // Güncel sorularda haberler önce gelir.
    var results = [
      if (lists.length > 2) ...lists[2],
      ...lists[0],
      ...lists[1]
    ];
    if (results.length < 2 && !quick) {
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
        .timeout(timeout);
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

  Future<List<ResearchResult>> _news(String q) async {
    final r = await _client
        .get(
            Uri.https('news.google.com', '/rss/search',
                {'q': q, 'hl': 'tr', 'gl': 'TR', 'ceid': 'TR:tr'}),
            headers: _headers)
        .timeout(timeout);
    if (r.statusCode != 200) throw ResearchException('HTTP ${r.statusCode}');
    String tag(String item, String name) =>
        (RegExp('<$name[^>]*>([\\s\\S]*?)</$name>').firstMatch(item)?[1] ?? '')
            .replaceAll('<![CDATA[', '')
            .replaceAll(']]>', '')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .replaceAll('&apos;', "'")
            .replaceAll('&amp;', '&');
    return [
      for (final m in RegExp(r'<item>([\s\S]*?)</item>')
          .allMatches(utf8.decode(r.bodyBytes))
          .take(6))
        if (tag(m[1]!, 'title').isNotEmpty && tag(m[1]!, 'link').isNotEmpty)
          ResearchResult(Source(tag(m[1]!, 'title'), tag(m[1]!, 'link')),
              'Haber başlığı (${tag(m[1]!, 'pubDate')}): ${tag(m[1]!, 'title')}')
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
