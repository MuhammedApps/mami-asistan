/// Proje Merkezi, e-posta taslağı, GitHub dal/PR, anlam vektörleri ve büyük
/// dosya yükleme.
library;

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'studio.dart';

// ---------------------------------------------------------------- Projeler

class Project {
  Project(
      {required this.id,
      required this.name,
      this.description = '',
      this.repo = '',
      List<String>? taskIds,
      List<String>? chatIds})
      : taskIds = taskIds ?? [],
        chatIds = chatIds ?? [];
  final String id;
  String name;
  String description;
  String repo;
  final List<String> taskIds;
  final List<String> chatIds;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'repo': repo,
        'tasks': taskIds,
        'chats': chatIds
      };
  factory Project.fromJson(Map<String, dynamic> j) => Project(
      id: j['id'] as String,
      name: j['name'] as String,
      description: j['description'] as String? ?? '',
      repo: j['repo'] as String? ?? '',
      taskIds: [...(j['tasks'] as List? ?? const []).cast<String>()],
      chatIds: [...(j['chats'] as List? ?? const []).cast<String>()]);
}

// ---------------------------------------------------------------- E-posta

const emailFormat = 'Yalnızca JSON yaz: {"konu":"...","metin":"..."}. '
    'Bilmediğin ad, tarih ve sayıları uydurma; [köşeli parantez] içinde bırak.';

({String subject, String body}) parseEmail(String text) {
  final j = looseJson(text) as Map;
  return (subject: '${j['konu'] ?? ''}', body: '${j['metin'] ?? ''}');
}

/// Kullanıcının e-posta uygulamasında taslak açar; MAMI göndermez.
Uri mailtoUri(String to, String subject, String body) => Uri.parse(
    'mailto:${Uri.encodeComponent(to.trim()).replaceAll('%40', '@')}'
    '?subject=${Uri.encodeComponent(subject)}'
    '&body=${Uri.encodeComponent(body)}');

// ---------------------------------------------------------------- GitHub PR

/// Kullanıcının verdiği anahtarla YENİ bir dalda tek dosya değiştirip PR açar.
/// Varsayılan dala asla yazmaz, birleştirme yapmaz.
class GitHubWriter {
  GitHubWriter(this.token, {http.Client? client})
      : _client = client ?? http.Client();
  final String token;
  final http.Client _client;

  Future<dynamic> _call(String method, String path,
      [Map<String, Object?>? body, Map<String, String>? query]) async {
    final request = http.Request(
        method, Uri.https('api.github.com', path, query))
      ..followRedirects = false
      ..headers.addAll({
        'authorization': 'Bearer $token',
        'accept': 'application/vnd.github+json',
        'user-agent': 'MAMIAsistan/1.0',
      });
    if (body != null) request.body = jsonEncode(body);
    final r = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 20)));
    if (r.statusCode >= 300) {
      throw FormatException('GitHub isteği reddedildi (${r.statusCode}). '
          'Anahtarın bu depoda "Contents" ve "Pull requests" yazma izni var mı?');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<String> openPullRequest(
      {required String owner,
      required String repo,
      required String base,
      required String path,
      required String content,
      required String title,
      required String branch}) async {
    if (branch == base || !branch.startsWith('mami/')) {
      throw const FormatException('Yalnızca yeni bir mami/ dalına yazılır.');
    }
    final root = '/repos/$owner/$repo';
    final ref = await _call('GET', '$root/git/ref/heads/$base') as Map;
    final current = await _call(
        'GET', '$root/contents/$path', null, {'ref': base}) as Map;
    await _call('POST', '$root/git/refs', {
      'ref': 'refs/heads/$branch',
      'sha': (ref['object'] as Map)['sha'],
    });
    await _call('PUT', '$root/contents/$path', {
      'message': title,
      'content': base64Encode(utf8.encode(content)),
      'sha': current['sha'],
      'branch': branch,
    });
    final pr = await _call('POST', '$root/pulls', {
      'title': title,
      'head': branch,
      'base': base,
      'body': 'MAMI Asistan tarafından önerildi; birleştirmeden önce '
          'inceleyin.',
    }) as Map;
    return '${pr['html_url']}';
  }

  /// PR dalında deponun kendi otomatik testlerinin durumu.
  Future<String> checks(String owner, String repo, String branch) async {
    final data = await _call(
        'GET', '/repos/$owner/$repo/commits/$branch/check-runs') as Map;
    final runs = data['check_runs'] as List;
    if (runs.isEmpty) return 'Henüz test sonucu yok (ya da depoda test yok).';
    return [
      for (final r in runs)
        '${(r as Map)['name']}: ${r['conclusion'] ?? r['status']}'
    ].join('\n');
  }
}

// ---------------------------------------------------------------- Anlam vektörü

/// Gemini embedding (ücretsiz katman). Metinler 100'lük paketler halinde.
Future<List<List<double>>> embedTexts(String apiKey, List<String> texts,
    {http.Client? client, String model = 'gemini-embedding-001'}) async {
  final c = client ?? http.Client();
  final out = <List<double>>[];
  for (var i = 0; i < texts.length; i += 100) {
    final r = await c
        .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/'
                'models/$model:batchEmbedContents'),
            headers: {
              'x-goog-api-key': apiKey,
              'content-type': 'application/json'
            },
            body: jsonEncode({
              'requests': [
                for (final t in texts.sublist(i, min(i + 100, texts.length)))
                  {
                    'model': 'models/$model',
                    'content': {
                      'parts': [
                        {'text': t.isEmpty ? '-' : t}
                      ]
                    },
                    'outputDimensionality': 256,
                  }
              ]
            }))
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) {
      throw FormatException(r.statusCode == 429
          ? 'Ücretsiz kota doldu; sonra deneyin.'
          : 'Anlam bağları alınamadı (${r.statusCode}).');
    }
    out.addAll([
      for (final e in (jsonDecode(r.body) as Map)['embeddings'] as List)
        [for (final v in (e as Map)['values'] as List) (v as num).toDouble()]
    ]);
  }
  return out;
}

double cosine(List<double> a, List<double> b) {
  var dot = 0.0, x = 0.0, y = 0.0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    dot += a[i] * b[i];
    x += a[i] * a[i];
    y += b[i] * b[i];
  }
  return x == 0 || y == 0 ? 0 : dot / sqrt(x * y);
}

// ---------------------------------------------------------------- Büyük dosya

const maxUploadBytes = 100 * 1024 * 1024;

/// Gemini Files API: yükler, hazır olmasını bekler, iş bitince siler.
class GeminiFiles {
  GeminiFiles(this.apiKey,
      {http.Client? client, this.poll = const Duration(seconds: 3)})
      : _client = client ?? http.Client();
  final String apiKey;
  final Duration poll;
  final http.Client _client;
  static const _host = 'https://generativelanguage.googleapis.com';

  Future<({String name, String uri})> upload(
      List<int> bytes, String mime) async {
    if (bytes.length > maxUploadBytes) {
      throw const FormatException('Dosya 100 MB sınırını aşıyor.');
    }
    final start = await _client.post(Uri.parse('$_host/upload/v1beta/files'),
        headers: {
          'x-goog-api-key': apiKey,
          'x-goog-upload-protocol': 'resumable',
          'x-goog-upload-command': 'start',
          'x-goog-upload-header-content-length': '${bytes.length}',
          'x-goog-upload-header-content-type': mime,
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'file': {'display_name': 'mami'}
        }));
    final target = Uri.tryParse(start.headers['x-goog-upload-url'] ?? '');
    if (start.statusCode != 200 ||
        target == null ||
        !target.host.endsWith('googleapis.com')) {
      throw FormatException('Yükleme başlatılamadı (${start.statusCode}).');
    }
    final done = await _client.post(target,
        headers: {
          'x-goog-upload-command': 'upload, finalize',
          'x-goog-upload-offset': '0',
        },
        body: bytes);
    if (done.statusCode != 200) {
      throw FormatException('Yüklenemedi (${done.statusCode}).');
    }
    var file = (jsonDecode(done.body) as Map)['file'] as Map;
    for (var i = 0; i < 40 && file['state'] == 'PROCESSING'; i++) {
      await Future<void>.delayed(poll);
      final r = await _client.get(
          Uri.parse('$_host/v1beta/${file['name']}'),
          headers: {'x-goog-api-key': apiKey});
      file = jsonDecode(r.body) as Map;
    }
    if (file['state'] != 'ACTIVE') {
      throw const FormatException('Dosya işlenemedi.');
    }
    return (name: '${file['name']}', uri: '${file['uri']}');
  }

  Future<void> delete(String name) async {
    try {
      await _client.delete(Uri.parse('$_host/v1beta/$name'),
          headers: {'x-goog-api-key': apiKey});
    } catch (_) {}
  }
}
