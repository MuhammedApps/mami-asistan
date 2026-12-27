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
}
