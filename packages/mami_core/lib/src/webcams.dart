/// Halka açık, kamera sahibinin kendi paylaştığı canlı kameralar (Windy.com
/// Webcams API) ve yer adından koordinat bulma (Open-Meteo, anahtarsız).
/// Rastgele/izinsiz IP kameralarını taramaz; yalnızca bu servise kayıtlı,
/// kamera sahibinin onayladığı kameraları listeler.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

class Webcam {
  const Webcam(this.id, this.title, this.place, this.lat, this.lon,
      this.thumbnail, this.pageUrl);
  final String id;
  final String title;
  final String place;
  final double lat;
  final double lon;
  final String thumbnail;

  /// Kameranın kendi sayfası; canlı görüntü oradan açılır. MAMI bağlantı
  /// uydurmaz — API bir bağlantı vermediyse o kamera listeye eklenmez.
  final String pageUrl;
}

class WebcamException implements Exception {
  const WebcamException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Windy Webcams API v3 yanıtı. Alan adları sürümle değişebilir; her alan
/// birkaç olası adla, null-güvenli okunur.
List<Webcam> parseWebcams(String body) {
  final list = (jsonDecode(body) as Map)['webcams'] as List? ?? const [];
  final out = <Webcam>[];
  for (final item in list) {
    final m = item as Map;
    final link =
        m['url'] ?? (m['urls'] as Map?)?['detail'] ?? (m['player'] as Map?)?['live'];
    if (link == null) continue;
    final loc = m['location'] as Map? ?? const {};
    final img = (m['images'] as Map?)?['current'] as Map? ?? const {};
    num? number(Object? v) => v is num ? v : null;
    out.add(Webcam(
      '${m['id'] ?? out.length}',
      '${m['title'] ?? 'Kamera'}',
      [loc['city'], loc['region'], loc['country']]
          .where((v) => v != null && '$v'.trim().isNotEmpty)
          .join(', '),
      number(loc['latitude'])?.toDouble() ?? 0,
      number(loc['longitude'])?.toDouble() ?? 0,
      '${img['thumbnail'] ?? img['preview'] ?? ''}',
      '$link',
    ));
  }
  return out;
}

class WebcamService {
  WebcamService(
      {http.Client? client, this.timeout = const Duration(seconds: 10)})
      : _client = client ?? http.Client();
  final http.Client _client;
  final Duration timeout;

  /// [radiusKm] içindeki kameralar, yakınlık sırasına göre.
  Future<List<Webcam>> nearby(String apiKey, double lat, double lon,
      {double radiusKm = 20, int limit = 10}) async {
    if (apiKey.trim().isEmpty) {
      throw const WebcamException(
          'Önce Ayarlar\'dan ücretsiz bir Windy Webcams API anahtarı ekleyin '
          '(api.windy.com/webcams).');
    }
    final http.Response r;
    try {
      r = await _client
          .get(
              Uri.https('api.windy.com', '/webcams/api/v3/webcams', {
                'nearby': '$lat,$lon,${radiusKm.round()}',
                'limit': '$limit',
                'include': 'location,images,urls',
              }),
              headers: {'x-windy-api-key': apiKey})
          .timeout(timeout);
    } catch (_) {
      throw const WebcamException(
          'Windy sunucusuna ulaşılamadı. İnternet bağlantınızı kontrol edin.');
    }
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw const WebcamException(
          'Windy API anahtarı geçersiz ya da reddedildi.');
    }
    if (r.statusCode == 429) {
      throw const WebcamException('Windy ücretsiz kotası doldu; sonra deneyin.');
    }
    if (r.statusCode != 200) {
      throw WebcamException('Kameralar alınamadı (${r.statusCode}).');
    }
    try {
      return parseWebcams(r.body);
    } catch (_) {
      throw const WebcamException('Yanıt anlaşılamadı.');
    }
  }
}

class GeoPlace {
  const GeoPlace(this.name, this.lat, this.lon);
  final String name;
  final double lat;
  final double lon;
}

/// Anahtarsız, ücretsiz yer adı → koordinat (hava durumuyla aynı kaynak).
Future<GeoPlace?> geocodePlace(String query,
    {http.Client? client,
    Duration timeout = const Duration(seconds: 5)}) async {
  final c = client ?? http.Client();
  final http.Response r;
  try {
    r = await c
        .get(Uri.https('geocoding-api.open-meteo.com', '/v1/search',
            {'name': query, 'count': '1', 'language': 'tr'}))
        .timeout(timeout);
  } catch (_) {
    return null;
  }
  if (r.statusCode != 200) return null;
  final results =
      (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['results'] as List?;
  if (results == null || results.isEmpty) return null;
  final p = results.first as Map;
  final lat = p['latitude'], lon = p['longitude'];
  if (lat is! num || lon is! num) return null;
  return GeoPlace('${p['name']}', lat.toDouble(), lon.toDouble());
}
