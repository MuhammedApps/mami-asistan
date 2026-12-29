import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Ücretsiz katmanda sunulan varsayılan modeller. Ayarlardan değiştirilebilir.
/// En az "düşünen" ve en hızlı yanıt veren model varsayılandır.
const geminiDefaultModel = 'gemini-3.5-flash-lite';

/// "Güçlü yanıt" açıkken kullanılan model; ücretsiz kotası azdır, dolunca
/// hafif modellere geçilir.
const geminiStrongModel = 'gemini-3.8-flash';
const geminiSuggestedModels = [
  'gemini-3.5-flash-lite',
  'gemini-3.1-flash-lite',
  'gemini-3.8-flash',
  'gemini-flash-latest',
];

enum GeminiErrorKind { noKey, badKey, quota, model, network, server, blocked, tooLarge, other }

class GeminiException implements Exception {
  GeminiException(this.kind, this.message, {this.retryAfter});
  final GeminiErrorKind kind;
  final String message;
  final Duration? retryAfter;
  @override
  String toString() => message;
}

/// Yanıt akışından gelen ham "part" (metin, functionCall, thoughtSignature).
typedef Part = Map<String, dynamic>;

class GeminiClient {
  GeminiClient({
    http.Client Function()? clientFactory,
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    this.timeout = const Duration(seconds: 90),
    this.retryDelay = const Duration(milliseconds: 800),
  }) : _factory = clientFactory ?? _keepAlive;

  /// Bağlantı açık tutulur; her mesajda yeniden TLS el sıkışması yapılmaz.
  static http.Client _keepAlive() =>
      IOClient(HttpClient()..idleTimeout = const Duration(minutes: 3));

  /// Sunucu yoğunsa tüm modeller denendikten sonra beklenen süre.
  final Duration retryDelay;
  http.Client? _client;
  int _running = 0;

  final http.Client Function() _factory;
  final String baseUrl;
  final Duration timeout;
  int _epoch = 0;

  /// Süren tüm istekleri keser.
  void cancel() {
    _epoch++;
    // Boştaki bağlantı korunur; yalnızca süren istek varsa kesilir.
    if (_running > 0) _drop();
  }

  void _drop() {
    _client?.close();
    _client = null;
  }

  static String _cleanModel(String model) {
    final m = model.trim().replaceFirst('models/', '');
    if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(m)) {
      throw GeminiException(GeminiErrorKind.model, 'Geçersiz model adı.');
    }
    return m;
  }

  /// Anahtar yalnızca başlıkta gönderilir; URL'ye asla yazılmaz.
  Map<String, String> _headers(String key) =>
      {'x-goog-api-key': key, 'content-type': 'application/json'};

  /// Seçili model yoğunsa (5xx) sırayla denenecek ücretsiz modeller.
  static List<String> fallbackChain(String model) => <String>{
        model,
        'gemini-3.5-flash-lite',
        'gemini-3.1-flash-lite',
        'gemini-3.8-flash',
      }.toList();

  /// Yanıtı akıtır. Sunucu yoğunsa başka modelle, bağlantı koptuysa yeni
  /// bağlantıyla kendiliğinden yeniden dener; yanıt başladıktan sonra denemez.
  Stream<Part> stream({
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> contents,
    String? system,
    List<Map<String, dynamic>>? tools,
    String? thinkingLevel,
  }) async* {
    if (apiKey.trim().isEmpty) {
      throw GeminiException(GeminiErrorKind.noKey,
          'Gemini API anahtarı girilmemiş. Ayarlar ekranından ekleyin.');
    }
    final epoch = _epoch;
    final chain = fallbackChain(_cleanModel(model));
    final attempts = [...chain, chain.first];
    GeminiException? failure;
    var reconnected = false;
    for (var i = 0; i < attempts.length; i++) {
      if (i == chain.length) {
        // Kota hatasında aynı modele yeniden istek gönderilmez.
        if (failure?.kind == GeminiErrorKind.quota) break;
        await Future<void>.delayed(retryDelay);
      }
      if (epoch != _epoch) return;
      var received = false;
      try {
        await for (final part in _once(
            apiKey, attempts[i], contents, system, tools, thinkingLevel)) {
          received = true;
          yield part;
        }
        return;
      } on GeminiException catch (e) {
        if (epoch != _epoch) return;
        if (received) rethrow;
        if (e.kind == GeminiErrorKind.network && !reconnected) {
          reconnected = true;
          _drop();
          i--;
          continue;
        }
        // Yedek model bu anahtarda yoksa atlanır, asıl hata korunur.
        final missingSpare =
            e.kind == GeminiErrorKind.model && attempts[i] != chain.first;
        final next = e.kind == GeminiErrorKind.server ||
            e.kind == GeminiErrorKind.quota;
        if (!next && !missingSpare) {
          // Yedekte kota dolduysa kullanıcıya asıl neden söylenir.
          if (attempts[i] != chain.first && failure != null) continue;
          rethrow;
        }
        // Kullanıcıya seçtiği modelin hatası söylenir.
        if (!missingSpare && (attempts[i] == chain.first || failure == null)) {
          failure = e;
        }
      }
    }
    throw failure!;
  }

  Stream<Part> _once(
    String apiKey,
    String model,
    List<Map<String, dynamic>> contents,
    String? system,
    List<Map<String, dynamic>>? tools,
    String? thinkingLevel,
  ) async* {
    // Hafif modellerin varsayılanı zaten en az düşünmedir.
    final level = model.contains('lite') ? null : thinkingLevel;
    final epoch = _epoch;
    final client = _client ??= _factory();
    _running++;
    try {
      final request = http.Request('POST',
          Uri.parse('$baseUrl/models/$model:streamGenerateContent?alt=sse'))
        ..headers.addAll(_headers(apiKey.trim()))
        ..body = jsonEncode({
          'contents': contents,
          if (system != null)
            'systemInstruction': {
              'parts': [
                {'text': system}
              ]
            },
          if (level != null)
            'generationConfig': {
              'thinkingConfig': {'thinkingLevel': level}
            },
          if (tools != null && tools.isNotEmpty)
            'tools': [
              {'functionDeclarations': tools}
            ],
        });
      final response = await client.send(request).timeout(timeout);
      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        // Model bu ayarı tanımıyorsa ayarsız yeniden dene.
        if (level != null &&
            response.statusCode == 400 &&
            body.toLowerCase().contains('thinking')) {
          yield* _once(apiKey, model, contents, system, tools, null);
          return;
        }
        throw errorFrom(response.statusCode, body);
      }
      var received = false;
      await for (final line in response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(timeout)) {
        if (!line.startsWith('data:')) continue;
        final data = jsonDecode(line.substring(5)) as Map<String, dynamic>;
        final block = (data['promptFeedback'] as Map?)?['blockReason'];
        if (block != null) {
          throw GeminiException(GeminiErrorKind.blocked,
              'İstek güvenlik filtresine takıldı ($block).');
        }
        final candidates = data['candidates'] as List?;
        if (candidates == null || candidates.isEmpty) continue;
        final parts =
            ((candidates.first as Map)['content'] as Map?)?['parts'] as List?;
        for (final p in parts ?? const []) {
          received = true;
          yield p as Part;
        }
      }
      if (!received && epoch == _epoch) {
        throw GeminiException(
            GeminiErrorKind.other, 'Model boş yanıt döndürdü.');
      }
    } on GeminiException {
      rethrow;
    } catch (e) {
      if (epoch != _epoch) return;
      throw GeminiException(GeminiErrorKind.network,
          'Gemini sunucusuna ulaşılamadı. İnternet bağlantınızı kontrol edin.');
    } finally {
      _running--;
    }
  }

  /// Anahtarı doğrular ve metin üretebilen modelleri listeler.
  Future<List<String>> listModels(String apiKey) async {
    final client = _factory();
    try {
      final r = await client
          .get(Uri.parse('$baseUrl/models?pageSize=200'),
              headers: _headers(apiKey.trim()))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) throw errorFrom(r.statusCode, r.body);
      final models = (jsonDecode(r.body) as Map)['models'] as List? ?? [];
      return [
        for (final m in models.cast<Map<String, dynamic>>())
          if ((m['supportedGenerationMethods'] as List? ?? [])
              .contains('generateContent'))
            (m['name'] as String).replaceFirst('models/', '')
      ];
    } on GeminiException {
      rethrow;
    } catch (_) {
      throw GeminiException(
          GeminiErrorKind.network, 'Sunucuya ulaşılamadı.');
    } finally {
      client.close();
    }
  }

  static GeminiException errorFrom(int status, String body) {
    var detail = '';
    Duration? retry;
    var daily = false;
    try {
      var json = jsonDecode(body);
      if (json is List) json = json.first;
      final error = (json as Map)['error'] as Map;
      detail = error['message'] as String? ?? '';
      for (final d in error['details'] as List? ?? const []) {
        final map = d as Map;
        final delay = map['retryDelay'] as String?;
        if (delay != null) {
          final s = double.tryParse(delay.replaceAll('s', ''));
          if (s != null) retry = Duration(seconds: s.ceil());
        }
        for (final v in map['violations'] as List? ?? const []) {
          if ('${(v as Map)['quotaId']}'.contains('PerDay')) daily = true;
        }
      }
    } catch (_) {}

    if (status == 429) {
      final wait = daily
          ? 'Günlük kota dolmuş görünüyor; yarın tekrar deneyin.'
          : retry != null
              ? 'Yaklaşık ${retry.inSeconds} saniye sonra tekrar deneyin.'
              : 'Bir süre sonra tekrar deneyin.';
      return GeminiException(
          GeminiErrorKind.quota,
          'Ücretsiz kullanım limiti doldu. $wait '
          'MAMI ücretli plana otomatik geçmez.',
          retryAfter: retry);
    }
    final lower = detail.toLowerCase();
    if (status == 401 ||
        status == 403 ||
        (status == 400 && lower.contains('api key'))) {
      return GeminiException(GeminiErrorKind.badKey,
          'API anahtarı reddedildi. Ayarlardan anahtarı kontrol edin.');
    }
    if (status == 404) {
      return GeminiException(GeminiErrorKind.model,
          'Seçili model bulunamadı. Ayarlardan başka bir model seçin.');
    }
    if (status == 413) {
      return GeminiException(
          GeminiErrorKind.tooLarge, 'Dosya bu istek için çok büyük.');
    }
    if (status >= 500) {
      return GeminiException(GeminiErrorKind.server,
          'Gemini şu anda yoğun veya kullanılamıyor ($status). Sonra tekrar deneyin.');
    }
    return GeminiException(GeminiErrorKind.other,
        'Gemini hatası ($status)${detail.isEmpty ? '' : ': $detail'}');
  }
}
