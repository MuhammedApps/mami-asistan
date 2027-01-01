import 'dart:convert';

import 'package:http/http.dart' as http;

import 'gemini.dart';

/// OpenAI uyumlu sohbet servisleri. Groq'un ücretsiz katmanı vardır; xAI
/// (Grok) kullandıkça ücretlidir.
const altProviders = {
  'groq': (
    label: 'Groq (ücretsiz katman)',
    url: 'https://api.groq.com/openai/v1/chat/completions',
    model: 'openai/gpt-oss-120b'
  ),
  'xai': (
    label: 'Grok — xAI (ÜCRETLİ)',
    url: 'https://api.x.ai/v1/chat/completions',
    model: 'grok-4.3'
  ),
};

typedef AltModel = ({String url, String key, String model});

/// Gemini biçimindeki geçmişi OpenAI iletilerine çevirir (yalnız metin).
List<Map<String, String>> altMessages(
        List<Map<String, dynamic>> contents, String system) =>
    [
      {'role': 'system', 'content': system},
      for (final c in contents)
        {
          'role': c['role'] == 'model' ? 'assistant' : 'user',
          'content': [
            for (final p in c['parts'] as List)
              if ((p as Map)['text'] is String) p['text'] as String
          ].join('\n')
        }
    ];

Future<String> altChat(AltModel alt, List<Map<String, String>> messages,
    {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c
        .post(Uri.parse(alt.url),
            headers: {
              'authorization': 'Bearer ${alt.key}',
              'content-type': 'application/json',
            },
            body: jsonEncode({'model': alt.model, 'messages': messages}))
        .timeout(const Duration(seconds: 40));
    if (r.statusCode != 200) {
      throw GeminiException(
          r.statusCode == 401 || r.statusCode == 403
              ? GeminiErrorKind.badKey
              : r.statusCode == 429
                  ? GeminiErrorKind.quota
                  : GeminiErrorKind.other,
          switch (r.statusCode) {
            401 || 403 => 'Seçili servisin API anahtarı kabul edilmedi.',
            429 => 'Seçili servisin kullanım sınırı doldu.',
            404 => 'Seçili model bulunamadı; Ayarlar\'dan model adını '
                'güncelleyin.',
            _ => 'Seçili servis hata verdi (${r.statusCode}).',
          });
    }
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return '${(j['choices'] as List).first['message']['content'] ?? ''}';
  } on GeminiException {
    rethrow;
  } catch (_) {
    throw GeminiException(
        GeminiErrorKind.network, 'Seçili servise ulaşılamadı.');
  } finally {
    if (client == null) c.close();
  }
}
