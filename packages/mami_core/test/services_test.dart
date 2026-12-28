import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

GeminiClient client(int status, Object body) => GeminiClient(
    clientFactory: () => MockClient(
        (_) async => http.Response(jsonEncode(body), status)));

void main() {
  test('anahtar yalnızca başlıkta gider', () async {
    late http.BaseRequest seen;
    final c = GeminiClient(
        clientFactory: () => MockClient((r) async {
              seen = r;
              return http.Response(
                  jsonEncode({
                    'models': [
                      {
                        'name': 'models/a',
                        'supportedGenerationMethods': ['generateContent']
                      },
                      {
                        'name': 'models/embed',
                        'supportedGenerationMethods': ['embedContent']
                      }
                    ]
                  }),
                  200);
            }));
    expect(await c.listModels('GIZLI'), ['a']);
    expect(seen.headers['x-goog-api-key'], 'GIZLI');
    expect(seen.url.toString(), isNot(contains('GIZLI')));
  });

  test('hata türleri', () async {
    Future<GeminiErrorKind> kind(int s, String m) async {
      try {
        await client(s, {'error': {'message': m}}).listModels('k');
      } on GeminiException catch (e) {
        return e.kind;
      }
      return GeminiErrorKind.other;
    }

    expect(await kind(400, 'API key not valid'), GeminiErrorKind.badKey);
    expect(await kind(404, 'no model'), GeminiErrorKind.model);
    expect(await kind(429, 'x'), GeminiErrorKind.quota);
    expect(await kind(503, 'x'), GeminiErrorKind.server);
  });

  test('model adı URL enjeksiyonuna izin vermez', () {
    expect(
        client(200, {}).stream(
            apiKey: 'k', model: '../x?key=1', contents: const []).drain(),
        throwsA(isA<GeminiException>()));
  });

  test('cancel akışı hatasız bitirir', () async {
    final controller = StreamController<List<int>>();
    final c = GeminiClient(
        clientFactory: () => MockClient.streaming(
            (_, __) async => http.StreamedResponse(controller.stream, 200)));
    final done = c.stream(apiKey: 'k', model: 'm', contents: const []).toList();
    await Future<void>.delayed(Duration.zero);
    c.cancel();
    controller.addError(const SocketException('kapandı'));
    expect(await done, isEmpty);
    await controller.close();
  });

  test('DOCX metni çevrimdışı çıkarılır', () {
    const xml = '<w:document><w:body>'
        '<w:p><w:r><w:t>Merhaba &amp; selam</w:t></w:r></w:p>'
        '<w:p><w:r><w:t xml:space="preserve">İkinci </w:t></w:r><w:r><w:t>satır</w:t></w:r></w:p>'
        '</w:body></w:document>';
    final zip = ZipEncoder().encode(Archive()
      ..addFile(ArchiveFile.bytes('word/document.xml', utf8.encode(xml))));
    expect(docxToText(Uint8List.fromList(zip)), 'Merhaba & selam\nİkinci satır');
    expect(() => docxToText(Uint8List.fromList(ZipEncoder().encode(Archive()))),
        throwsFormatException);
  });

  test('büyük dosya reddedilir', () {
    expect(
        () => attachmentPart(
            'a.pdf', 'application/pdf', Uint8List(maxAttachmentBytes + 1)),
        throwsFormatException);
    expect(mimeForName('Rapor.PDF'), 'application/pdf');
    expect(mimeForName('a.exe'), isNull);
  });

  test('bozuk veri dosyası yedeklenir, uygulama açılır', () async {
    final dir = await Directory.systemTemp.createTemp('mami');
    File('${dir.path}/gorevler.json').writeAsStringSync('{bozuk');
    final stores = Stores(dir);
    await stores.load();
    expect(stores.tasks.items, isEmpty);
    expect(File('${dir.path}/gorevler.json.bozuk').existsSync(), isTrue);
    await dir.delete(recursive: true);
  });

  test('araştırma kaynakları erişilemezse açık hata verir', () {
    final r = ResearchService(
        client: MockClient((_) async => http.Response('', 500)));
    expect(r.search('x'), throwsA(isA<ResearchException>()));
  });

  test('düşünme düzeyi gönderilir; desteklenmezse ayarsız denenir', () async {
    final bodies = <String>[];
    final c = GeminiClient(
        clientFactory: () => MockClient((r) async {
              bodies.add(r.body);
              return bodies.length == 1
                  ? http.Response('{"error":{"message":"thinking level"}}', 400)
                  : http.Response(
                      'data: {"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}\n\n',
                      200);
            }));
    final parts = await c
        .stream(
            apiKey: 'k',
            model: 'gemini-3.8-flash',
            contents: const [],
            thinkingLevel: 'low')
        .toList();
    expect(parts.single['text'], 'ok');
    expect(bodies[0], contains('thinkingLevel'));
    expect(bodies[1], isNot(contains('thinkingLevel')));
  });

  test('yoğun sunucuda (503) yedek modelle yanıt alınır', () async {
    final tried = <String>[];
    final c = GeminiClient(
        retryDelay: Duration.zero,
        clientFactory: () => MockClient((r) async {
              tried.add(r.url.pathSegments.last.split(':').first);
              return tried.length < 3
                  ? http.Response('{"error":{"message":"overloaded"}}', 503)
                  : http.Response(
                      'data: {"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}\n\n',
                      200);
            }));
    final parts = await c.stream(
        apiKey: 'k',
        model: 'gemini-3.8-flash',
        contents: const []).toList();
    expect(parts.single['text'], 'ok');
    expect(tried,
        ['gemini-3.8-flash', 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite']);
  });

  test('tüm modeller yoğunsa hata bir kez bildirilir', () async {
    var calls = 0;
    final c = GeminiClient(
        retryDelay: Duration.zero,
        clientFactory: () => MockClient((r) async {
              calls++;
              return http.Response('{}', 503);
            }));
    await expectLater(
        c.stream(apiKey: 'k', model: geminiDefaultModel, contents: const [])
            .toList(),
        throwsA(isA<GeminiException>()
            .having((e) => e.kind, 'tür', GeminiErrorKind.server)));
    expect(calls, 4);
  });

  test('selamlaşma internetsiz ve anında yanıtlanır', () {
    for (final t in ['Merhaba', 'sesim geliyor', 'Nasılsın?', 'teşekkürler']) {
      expect(parseCommand(t, DateTime(2027)), isA<SmallTalkCommand>(),
          reason: t);
    }
    expect(parseCommand('merhaba de Ahmet\'e', DateTime(2027)), isNull);
  });

  test('hangi soruların internete sorulacağı', () {
    for (final t in [
      'Ankara\'nın nüfusu kaç kişi',
      'Atatürk kimdir',
      'bugünkü dolar kuru',
      'son dakika haberleri',
      'internette kuantum bilgisayarı araştır'
    ]) {
      expect(needsResearch(t), isTrue, reason: t);
    }
    for (final t in [
      'bana bir şiir yaz',
      'benim görevlerim neler',
      'adım nedir',
      'sen kimsin',
      'teşekkür ederim'
    ]) {
      expect(needsResearch(t), isFalse, reason: t);
    }
    expect(searchQuery('Lütfen internette Mars hakkında bilgi ver'), 'mars');
  });

  test('güncel soruda haber başlıkları kaynak olur', () async {
    final r = ResearchService(
        client: MockClient((q) async => q.url.host == 'news.google.com'
            ? http.Response.bytes(
                utf8.encode('<rss><item><title>Dolar &amp; euro</title>'
                    '<link>https://ornek.com/1</link>'
                    '<pubDate>Mon, 28 Dec 2026</pubDate></item></rss>'),
                200)
            : http.Response('{}', 200)));
    final found = await r.search('dolar kuru');
    expect(found.single.source.title, 'Dolar & euro');
    expect(found.single.summary, contains('28 Dec 2026'));
  });
}
