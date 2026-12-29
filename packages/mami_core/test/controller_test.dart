import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  test('çevrimdışı komut API çağırmadan çalışır ve kalıcıdır', () async {
    h = await Harness.create(key: '');
    await h.controller.send('görev ekle: Sunum hazırla');
    expect(h.lastReply, contains('Sunum hazırla'));
    expect(h.requests, isEmpty);
    final again = Stores(h.dir);
    await again.load();
    expect(again.tasks.items.single.title, 'Sunum hazırla');
    expect(again.chats.items.single.messages, hasLength(2));
  });

  test('anahtar yoksa Türkçe uyarı; hata modele geri gönderilmez', () async {
    h = await Harness.create(key: '');
    await h.controller.send('Bir şey anlat');
    expect(h.lastReply, contains('API anahtarı girilmemiş'));
    final contents = await h.controller.buildContents(h.controller.current!);
    expect(contents, hasLength(1));
  });

  test('bilgi sorusunda arama tek model isteğine eklenir', () async {
    h = await Harness.create(replies: [
      () => sse([{'text': 'Ankara.'}])
    ], webSearch: true);
    await h.controller.send('Türkiye\'nin başkenti neresi, nerede?');
    expect(h.requests, hasLength(1));
    expect(jsonEncode(h.requests.single), contains('İnternetten bulunanlar'));
  });

  test('yazılı yanıt ve sesli okuma', () async {
    h = await Harness.create(replies: [
      () => sse([{'text': '**Merhaba**, '}, {'text': 'nasılsın?'}])
    ]);
    await h.controller.send('Kendini tanıt', speak: true);
    expect(h.lastReply, '**Merhaba**, nasılsın?');
    expect(h.speaker.spoken, ['Merhaba, nasılsın?']);
    expect(h.controller.state, AssistantState.idle);
    expect(jsonEncode(h.requests.single), isNot(contains('test-key')));
  });

  test('yanıt cümle cümle okunur, bitmesi beklenmez', () async {
    h = await Harness.create(replies: [
      () => sse([{'text': 'Bir. İki'}, {'text': ' üç.'}])
    ]);
    await h.controller.send('Kendini tanıt', speak: true);
    expect(h.lastReply, 'Bir. İki üç.');
    expect(h.speaker.spoken, ['Bir.', 'İki üç.']);
    expect(h.controller.state, AssistantState.idle);
    expect(jsonEncode(h.requests.single), isNot(contains('test-key')));
  });

  test('kota dolunca diğer modelleri dener, sonra uyarır', () async {
    http.StreamedResponse full() => http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode({
            'error': {
              'message': 'quota',
              'details': [
                {'retryDelay': '37s'}
              ]
            }
          }))),
          429);
    h = await Harness.create(replies: [full, full, full]);
    await h.controller.send('Bir şey anlat');
    expect(h.lastReply, contains('37 saniye'));
    expect(h.lastReply, contains('ücretli plana otomatik geçmez'));
    expect(h.controller.warning, isNotNull);
    // Her model yalnızca bir kez.
    expect(h.requests, hasLength(3));
  });

  test('araç çağrısı: görev ekler, thoughtSignature ve id korunur', () async {
    h = await Harness.create(replies: [
      () => sse([
            {
              'functionCall': {
                'name': 'add_task',
                'id': 'c1',
                'args': {'title': 'Test görevi'}
              },
              'thoughtSignature': 'imza'
            }
          ]),
      () => sse([{'text': 'Ekledim.'}]),
    ]);
    await h.controller.send('Listeme bir test görevi koyar mısın');
    expect(h.stores.tasks.items.single.title, 'Test görevi');
    expect(h.lastReply, 'Ekledim.');
    final second = h.requests[1]['contents'] as List;
    expect(second[second.length - 2]['parts'][0]['thoughtSignature'], 'imza');
    expect(second.last['parts'][0]['functionResponse']['id'], 'c1');
  });

  test('araştırma aracı kaynakları mesaja ekler', () async {
    h = await Harness.create(replies: [
      () => sse([
            {
              'functionCall': {
                'name': 'web_research',
                'args': {'query': 'Ankara'}
              }
            }
          ]),
      () => sse([{'text': 'Başkent Ankara.'}]),
    ]);
    await h.controller.send('Başkentimizi araştır');
    expect(h.controller.current!.messages.last.sources.single.url,
        'https://tr.wikipedia.org/wiki/Ankara');
  });

  test('cihaz işlemi onaysız çalışmaz', () async {
    h = await Harness.create();
    h.approve = false;
    await h.controller.send('sesi %30 yap');
    expect(h.device.ran, isEmpty);
    expect(h.lastReply, 'İşlem iptal edildi.');
    h.approve = true;
    await h.controller.send('sesi %30 yap');
    expect(h.device.ran.single.value, '30');
  });

  test('desteklenmeyen işlem açıkça belirtilir', () async {
    h = await Harness.create();
    await h.controller.send('feneri aç');
    expect(h.lastReply, contains('desteklenmiyor'));
  });

  test('modelin istediği cihaz işlemi de onay ister', () async {
    h = await Harness.create(replies: [
      () => sse([
            {
              'functionCall': {
                'name': 'device_action',
                'args': {'type': 'openUrl', 'value': 'https://example.com'}
              }
            }
          ]),
      () => sse([{'text': 'Tamam, açmadım.'}]),
    ]);
    h.approve = false;
    await h.controller.send('Şu siteye bak');
    expect(h.device.ran, isEmpty);
  });

  test('ekli dosya gönderilir ve takip sorusunda korunur', () async {
    h = await Harness.create(replies: [
      () => sse([{'text': 'Özet'}]),
      () => sse([{'text': 'Cevap'}]),
    ]);
    final file = File('${h.dir.path}/a.pdf')..writeAsBytesSync([1, 2, 3]);
    await h.controller.send('Özetle',
        attachment: Attachment(
            name: 'a.pdf', mime: 'application/pdf', path: file.path));
    await h.controller.send('Kaç sayfa?');
    final contents = h.requests[1]['contents'] as List;
    expect(contents.first['parts'][0]['inlineData']['data'], 'AQID');
  });

  test('hafıza sistem istemine girer ve silinebilir', () async {
    h = await Harness.create();
    await h.controller.send('bunu hatırla: Adım Muhammed');
    expect(h.controller.systemPrompt(), contains('Adım Muhammed'));
    await h.controller.forget(h.stores.memory.items.single);
    expect(h.controller.systemPrompt(), isNot(contains('Adım Muhammed')));
  });

  test('hatırlatıcı planlanır, zamanı gelince bir kez döner', () async {
    var now = DateTime(2026, 12, 25, 12);
    h = await Harness.create();
    final c = AssistantController(
        stores: h.stores,
        gemini: GeminiClient(),
        research: ResearchService(),
        apiKey: () async => '',
        model: () => geminiDefaultModel,
        speaker: h.speaker,
        device: h.device,
        scheduler: h.scheduler,
        confirm: (_) async => true,
        clock: () => now);
    await c.send('5 dakika sonra su iç hatırlat');
    expect(h.scheduler.scheduled, hasLength(1));
    expect(await c.takeDueReminders(), isEmpty);
    now = now.add(const Duration(minutes: 6));
    expect((await c.takeDueReminders()).single.text, 'su iç');
    expect(await c.takeDueReminders(), isEmpty);
  });

  test('sohbet silinebilir', () async {
    h = await Harness.create();
    await h.controller.send('saat kaç');
    await h.controller.deleteConversation(h.stores.chats.items.single);
    expect(h.stores.chats.items, isEmpty);
    expect(h.controller.current, isNull);
  });

  test('tek seferlik istek geçmişe yazılmaz; sessiz kayıt boş döner', () async {
    h = await Harness.create(replies: [
      () => sse([{'text': 'Cevap'}]),
      () => sse([{'text': '[sessiz]'}]),
    ]);
    expect(await h.controller.ask('Soru'), 'Cevap');
    expect(await h.controller.transcribe([0, 0]), '');
    expect(h.stores.chats.items, isEmpty);
  });
}
