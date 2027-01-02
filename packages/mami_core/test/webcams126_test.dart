import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('bağlantısız kamera listeye eklenmez', () {
    final cams = parseWebcams('{"webcams":['
        '{"id":1,"title":"Meydan","location":{"city":"İstanbul","country":"TR",'
        '"latitude":41.0,"longitude":28.9},'
        '"images":{"current":{"thumbnail":"t.jpg"}},'
        '"url":"https://windy.com/webcams/1"},'
        '{"id":2,"title":"Bağlantısız"}'
        ']}');
    expect(cams, hasLength(1));
    expect(cams.single.pageUrl, 'https://windy.com/webcams/1');
    expect(cams.single.place, 'İstanbul, TR');
  });

  test('anahtarsız çağrı reddedilir, 401 açıkça bildirilir', () async {
    final denied = WebcamService(
        client: MockClient((r) async => http.Response('', 401)));
    await expectLater(
        denied.nearby('k', 41, 29), throwsA(isA<WebcamException>()));

    final empty = WebcamService();
    await expectLater(
        empty.nearby('', 41, 29), throwsA(isA<WebcamException>()));
  });

  test('istek doğru uca ve başlıkla gider', () async {
    final service = WebcamService(client: MockClient((r) async {
      expect(r.url.host, 'api.windy.com');
      expect(r.headers['x-windy-api-key'], 'k');
      expect(r.url.queryParameters['nearby'], '41.0,29.0,15');
      return http.Response('{"webcams":[]}', 200);
    }));
    expect(await service.nearby('k', 41, 29, radiusKm: 15), isEmpty);
  });

  test('yer adı koordinata çevrilir', () async {
    final geo = await geocodePlace('Ankara',
        client: MockClient((r) async => http.Response(
            '{"results":[{"name":"Ankara","latitude":39.9,"longitude":32.8}]}',
            200)));
    expect(geo!.name, 'Ankara');
    expect(geo.lat, 39.9);
  });

  test('sohbet komutu kameraları kaynak olarak ekler', () async {
    final h = await Harness.create(key: '');
    addTearDown(h.dispose);
    h.controller.geocode = (q) async => GeoPlace(q, 39.9, 32.8);
    h.controller.webcamKey = () async => 'k';
    h.controller.webcams = WebcamService(
        client: MockClient((r) async => http.Response(
            '{"webcams":[{"id":1,"title":"Kizilay","location":'
            '{"city":"Ankara","country":"TR","latitude":39.9,"longitude":32.8},'
            '"url":"https://windy.com/webcams/1"}]}',
            200)));
    await h.controller.send('Ankara kameralarını göster');
    print('DEBUG: ' + h.lastReply);
    expect(h.lastReply, contains('Windy'));
    expect(h.controller.current!.messages.last.sources.single.url,
        'https://windy.com/webcams/1');
  });

  test('yer bulunamazsa nazik yanıt verir', () async {
    final h = await Harness.create(key: '');
    addTearDown(h.dispose);
    h.controller.geocode = (q) async => null;
    await h.controller.send('Marsistan kameralarını göster');
    expect(h.lastReply, contains('bulamadım'));
  });
}
