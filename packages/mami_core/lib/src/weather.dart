import 'dart:convert';

import 'package:http/http.dart' as http;

/// Open-Meteo: ücretsiz ve anahtarsız hava durumu. Yalnızca şehir adı ve
/// koordinatı gönderilir; konum izni kullanılmaz.
class WeatherService {
  WeatherService({http.Client? client, this.timeout = const Duration(seconds: 5)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final r = await _client.get(uri).timeout(timeout);
    if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  /// [cities]: aynı yer adının olası yazımları, sırayla denenir.
  Future<String> report(List<String> cities, {bool tomorrow = false}) async {
    try {
      for (final city in cities) {
        final found = await _get(Uri.https('geocoding-api.open-meteo.com',
            '/v1/search', {'name': city, 'count': '1', 'language': 'tr'}));
        final places = found['results'] as List?;
        if (places == null || places.isEmpty) continue;
        final place = places.first as Map<String, dynamic>;
        final data = await _get(
            Uri.https('api.open-meteo.com', '/v1/forecast', {
          'latitude': '${place['latitude']}',
          'longitude': '${place['longitude']}',
          'current': 'temperature_2m,weather_code',
          'daily': 'weather_code,temperature_2m_max,temperature_2m_min,'
              'precipitation_probability_max',
          'timezone': 'auto',
          'forecast_days': '2',
        }));
        return describe('${place['name']}', data, tomorrow);
      }
      return '"${cities.first}" adlı yeri bulamadım.';
    } catch (_) {
      return 'Hava durumu alınamadı. İnternet bağlantınızı kontrol edin.';
    }
  }

  /// Saatin yanında gösterilen kısa hava: "12°, açık"; alınamazsa boş.
  Future<String> brief(String city) async {
    try {
      final found = await _get(Uri.https('geocoding-api.open-meteo.com',
          '/v1/search', {'name': city, 'count': '1', 'language': 'tr'}));
      final place = (found['results'] as List).first as Map<String, dynamic>;
      final data = await _get(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '${place['latitude']}',
        'longitude': '${place['longitude']}',
        'current': 'temperature_2m,weather_code',
      }));
      final current = data['current'] as Map<String, dynamic>;
      return '${(current['temperature_2m'] as num).round()}°, '
          '${_sky(current['weather_code'] as num?)}';
    } catch (_) {
      return '';
    }
  }

  static String describe(
      String place, Map<String, dynamic> data, bool tomorrow) {
    final daily = data['daily'] as Map<String, dynamic>;
    final i = tomorrow ? 1 : 0;
    num? at(String key) => (daily[key] as List)[i] as num?;
    final low = at('temperature_2m_min')!.round();
    final high = at('temperature_2m_max')!.round();
    final rain = at('precipitation_probability_max')?.round();
    final tail = 'en düşük $low, en yüksek $high derece'
        '${rain == null ? '' : ', yağış olasılığı yüzde $rain'}.';
    if (tomorrow) {
      return '$place, yarın: ${_sky(at('weather_code'))}, $tail';
    }
    final current = data['current'] as Map<String, dynamic>;
    return '$place: şu an ${(current['temperature_2m'] as num).round()} derece, '
        '${_sky(current['weather_code'] as num?)}. Bugün $tail';
  }

  static String _sky(num? code) => switch (code?.toInt()) {
        0 => 'açık',
        1 || 2 => 'parçalı bulutlu',
        3 => 'kapalı',
        45 || 48 => 'sisli',
        51 || 53 || 55 || 56 || 57 => 'çisentili',
        61 || 63 || 65 || 66 || 67 || 80 || 81 || 82 => 'yağmurlu',
        71 || 73 || 75 || 77 || 85 || 86 => 'karlı',
        95 || 96 || 99 => 'gök gürültülü sağanak',
        _ => 'değişken',
      };
}
