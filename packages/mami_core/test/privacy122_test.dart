import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('hassas bilgiler bulunur ve gizlenir', () {
    const text = 'Mail ali.veli@ornek.com, telefon 0532 123 45 67, '
        'anahtar AIzaSyA1234567890abcdefghijklmn, şifrem: gizli123, '
        'Bahçe Mahallesi 12. Sokak No: 5';
    final kinds = {for (final f in findSensitive(text)) f.kind};
    expect(kinds, containsAll([
      SensitiveKind.email,
      SensitiveKind.phone,
      SensitiveKind.apiKey,
      SensitiveKind.address,
    ]));
    final masked = maskSensitive(text);
    for (final secret in ['ali.veli', '532 123', 'AIzaSy', 'gizli123']) {
      expect(masked, isNot(contains(secret)));
    }
    expect(findSensitive('Yarın saat 15 de 2027 bütçesi'), isEmpty);
  });

  test('onay olmadan gönderilmez; gizleyerek gönderim maskeler', () async {
    final h = await Harness.create(replies: [
      () => sse([
            {'text': 'Tamam.'}
          ])
    ]);
    addTearDown(h.dispose);
    var answer = Consent.cancel;
    h.controller.shield = () => true;
    h.controller.privacyGate = (_) async => answer;
    await h.controller.send('ali@ornek.com adresine ne yazmalıyım');
    expect(h.requests, isEmpty);
    expect(h.lastReply, 'Gönderilmedi.');

    answer = Consent.sendMasked;
    await h.controller.send('veli@ornek.com için bir selam cümlesi yaz');
    final sent = jsonEncode(h.requests.single);
    expect(sent, isNot(contains('@ornek.com')));
    expect(h.stores.audit.items, hasLength(2));
    expect(jsonEncode([for (final a in h.stores.audit.items) a.toJson()]),
        isNot(contains('ornek')));
  });

  test('brain map ortak kelimeyle bağlar, düzeltme uygulanır', () async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    h.stores.tasks.items
        .add(Task(id: '1', title: 'Robotik yarışması sunumu'));
    h.stores.memory.items
        .add(MemoryItem(id: '2', text: 'Robotik yarışması cuma günü'));
    h.stores.memory.items.add(MemoryItem(id: '3', text: 'Süt alınacak'));
    var g = buildBrain(h.stores, []);
    expect(g.links.single.reason, contains('roboti'));
    expect(g.search('süt').single.id, 'note:3');
    g = buildBrain(h.stores, [
      const BrainEdit('cut', 'note:2', 'task:1'),
      const BrainEdit('link', 'note:3', 'task:1'),
    ]);
    expect(g.links.single.manual, isTrue);
    g = buildBrain(h.stores, [const BrainEdit('hide', 'note:3')]);
    expect(g.nodes, hasLength(2));
  });

  test('derin araştırma sayfaları okur ve kaynakçayı kendisi yazar', () async {
    final page = '<html><script>x()</script><p>${'Uzun içerik cümlesi. ' * 40}</p>';
    final client = MockClient((r) async {
      if (r.url.host == 'html.duckduckgo.com') {
        return http.Response(
            '<a rel="x" class="result__a" href="//duckduckgo.com/l/?uddg='
            '${Uri.encodeComponent('https://ornek.org/a')}">Bir</a>'
            '<a class="result__a" href="https://kirik.org/b">İki</a>'
            '<a class="result__a" href="http://192.168.1.1/">Yerel</a>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'});
      }
      if (r.url.host == 'ornek.org') {
        return http.Response.bytes(utf8.encode(page), 200,
            headers: {'content-type': 'text/html'});
      }
      if (r.url.host == 'kirik.org') return http.Response('', 500);
      return http.Response('{}', 200,
          headers: {'content-type': 'application/json'});
    });
    var calls = 0;
    final deep = DeepResearch(
        client: client,
        search: ResearchService(client: client),
        ask: (p) async => ++calls == 1 ? 'alt sorgu' : '## Özet\nBulgu [1]');
    final report = await deep.run('deneme sorusu');
    expect(calls, 2);
    expect(report.read.single.url, 'https://ornek.org/a');
    expect(report.failed.single.url, 'https://kirik.org/b');
    expect(report.markdown, contains('[1] Bir — https://ornek.org/a'));
    expect(report.markdown, contains('yalnızca bir kaynak'));
    expect(report.markdown, isNot(contains('192.168')));
    expect(isPublicUrl(Uri.parse('http://127.0.0.1/')), isFalse);
  });
}
