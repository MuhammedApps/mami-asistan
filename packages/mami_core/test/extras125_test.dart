import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('e-posta taslağı kodlanır', () {
    final m = parseEmail('{"konu":"A & B","metin":"satır 1\\nsatır 2"}');
    final uri = mailtoUri('a@b.com', m.subject, m.body).toString();
    expect(uri, startsWith('mailto:a@b.com?subject=A%20%26%20B&body='));
  });

  test('PR yalnızca yeni dala yazılır', () async {
    final seen = <String>[];
    final writer = GitHubWriter('t', client: MockClient((r) async {
      seen.add('${r.method} ${r.url.path}');
      expect(r.url.host, 'api.github.com');
      if (r.method == 'GET' && r.url.path.contains('/git/ref/')) {
        return http.Response(jsonEncode({'object': {'sha': '1'}}), 200);
      }
      if (r.method == 'PUT') {
        expect(jsonDecode(r.body)['branch'], 'mami/x');
      }
      return http.Response(
          jsonEncode({'sha': '2', 'html_url': 'https://github.com/a/b/pull/1'}),
          200);
    }));
    Future<String> open(String branch) => writer.openPullRequest(
        owner: 'a',
        repo: 'b',
        base: 'main',
        path: 'f',
        content: 'c',
        title: 't',
        branch: branch);
    await expectLater(open('main'), throwsFormatException);
    expect(seen, isEmpty);
    expect(await open('mami/x'), endsWith('/pull/1'));
    expect(seen, hasLength(5));
  });

  test('anlam vektörü benzer düğümleri bağlar', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    h.stores.memory.items.add(MemoryItem(id: '1', text: 'kedi maması al'));
    h.stores.memory.items.add(MemoryItem(id: '2', text: 'veteriner randevusu'));
    h.stores.memory.items.add(MemoryItem(id: '3', text: 'vergi ödemesi'));
    final g = buildBrain(h.stores, [], vectors: {
      'note:1': [1, 0],
      'note:2': [.95, .1],
      'note:3': [0, 1],
    });
    expect(g.links.single.reason, startsWith('Anlamca yakın'));
    expect(cosine([1, 0], [0, 1]), 0);
  });

  test('büyük dosya yüklenir ve anahtar başka adrese gitmez', () async {
    final files = GeminiFiles('k', client: MockClient((r) async {
      if (r.headers['x-goog-upload-command'] == 'start') {
        return http.Response('', 200, headers: {
          'x-goog-upload-url': 'https://evil.example/upload'
        });
      }
      fail('ikinci istek gönderilmemeli');
    }));
    await expectLater(files.upload([1], 'audio/wav'), throwsFormatException);
  });

  test('görev merkezi araştırma görevine kaynak ekler', () async {
    final prompts = <String>[];
    final m = Mission(
        'iş',
        (p) async {
          prompts.add(p);
          return prompts.length == 1
              ? '[{"tur":"araştırma","baslik":"a"}]'
              : 'ok';
        },
        lookup: (q) async => 'KAYNAK-METNİ');
    await m.run();
    expect(prompts[1], contains('KAYNAK-METNİ'));
  });
}
