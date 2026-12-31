import 'dart:convert';

import 'package:http/http.dart' as http;

/// Günün başlıkları (Google Haberler RSS, anahtarsız) ve IP'den yaklaşık şehir.
class NewsService {
  NewsService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _timeout = Duration(seconds: 5);

  Future<List<String>> headlines({int count = 5}) async {
    try {
      final r = await _client
          .get(Uri.parse(
              'https://news.google.com/rss?hl=tr&gl=TR&ceid=TR:tr'))
          .timeout(_timeout);
      if (r.statusCode != 200) return const [];
      return parseHeadlines(utf8.decode(r.bodyBytes), count);
    } catch (_) {
      return const [];
    }
  }

  static List<String> parseHeadlines(String xml, int count) => RegExp(
          r'<item>.*?<title>(.*?)</title>',
          dotAll: true)
      .allMatches(xml)
      .take(count)
      .map((m) => m[1]!
          .replaceAll(RegExp(r'^<!\[CDATA\[|\]\]>$'), '')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&apos;', "'")
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&amp;', '&')
          .trim())
      .toList();

  /// İnternet bağlantısının göründüğü şehir; konum izni kullanılmaz.
  Future<String> city() async {
    try {
      final r = await _client
          .get(Uri.https('ipwho.is', '/', {'fields': 'success,city'}))
          .timeout(_timeout);
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return j['success'] == true ? '${j['city'] ?? ''}' : '';
    } catch (_) {
      return '';
    }
  }
}
