import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  const asks = {
    'Kamerayı aç': CameraAsk.open,
    'kamerayı kapat.': CameraAsk.close,
    'Röntgen modu': CameraAsk.xray,
    'röntgeni aç': null,
    'röntgen aç': CameraAsk.xray,
    'efekt moduna geç': CameraAsk.effect,
    'Kitap modunu aç': CameraAsk.book,
    'kitap oku': null,
    'kamerayı tam ekran yap': CameraAsk.full,
    'Telefon kamerasına geç': CameraAsk.phone,
    'röntgen nedir': null,
  };
  for (final e in asks.entries) {
    if (parseCameraAsk(e.key) != e.value) {
      throw StateError('kamera isteği: ${e.key} -> ${parseCameraAsk(e.key)}');
    }
  }
  group('uyandırma sözcüğü', () {
    var now = DateTime(2027, 1, 1, 12);
    WakeDetector detector([String word = defaultWakeWord]) =>
        WakeDetector(word: word, clock: () => now);

    test('sözcükle birlikte söylenen komut', () {
      final d = detector();
      expect(d.feed('hey mami saat kaç')!.command, 'saat kaç');
      expect(d.feed('ey mavi Chrome aç')!.command, 'Chrome aç');
      expect(d.feed('mavi gökyüzü'), isNull);
      expect(d.feed('hey mani müziği aç')!.command, 'müziği aç');
      expect(d.feed('mami notlarımı oku')!.command, 'notlarımı oku');
      expect(d.feed('hey hamit saat kaç')!.command, 'saat kaç');
      expect(d.feed('hamit saat kaç'), isNull, reason: '"hey" olmadan sayılmaz');
    });

    test('sözcükten sonra bekleme süresi', () {
      final d = detector();
      expect(d.feed('Hey MAMİ')!.command, '');
      now = now.add(const Duration(seconds: 3));
      expect(d.feed('müziği aç')!.command, 'müziği aç');
      expect(d.feed('müziği aç'), isNull);
      d.feed('hey mami');
      now = now.add(const Duration(seconds: 9));
      expect(d.feed('müziği aç'), isNull);
    });

    test('ilgisiz konuşma ve özel sözcük', () {
      expect(detector().feed('bugün hava çok güzel'), isNull);
      expect(detector().feed('dün akşam bana hey mami dedi'), isNull);
      final d = detector('bilgisayar');
      expect(d.feed('bilgisayar kapan')!.command, 'kapan');
      expect(d.feed('mami kapan'), isNull);
      expect(detector('').feed('herhangi bir şey'), isNull);
    });
  });

  test('özel komut eşleştirme ve yönlendirme', () {
    const phrases = ['müziği aç', 'müziği kapat', 'oyun modu'];
    expect(matchPhrase('Müziği aç.', phrases), 'müziği aç');
    expect(matchPhrase('muzigi kapat', phrases), 'müziği kapat');
    expect(matchPhrase('kapıyı aç', phrases), isNull);
    expect(routeToPc('bilgisayarda youtube.com aç', const []), 'youtube.com aç');
    expect(routeToPc('oyun modu', phrases), 'oyun modu');
    expect(routeToPc('saat kaç', phrases), isNull);
    expect(routeToPc('bilgisayar nedir', phrases), isNull);
  });

  test('ekran listeleri', () {
    final x = parseXrandr('Monitors: 2\n'
        ' 0: +*eDP-1 1920/344x1080/193+0+0  eDP-1\n'
        ' 1: +HDMI-1 2560/597x1440/336+1920+0  HDMI-1\n');
    expect(x.map((m) => m.label), ['eDP-1 (1920x1080)', 'HDMI-1 (2560x1440)']);
    expect(x.last.grimRegion, '1920,0 2560x1440');
    expect(x.last.maimRegion, '2560x1440+1920+0');
    final hypr = parseWaylandMonitors(
        '[{"name":"DP-1","x":0,"y":0,"width":3840,"height":2160,"scale":2.0}]');
    expect(hypr.single.width, 1920);
    final sway = parseWaylandMonitors('[{"name":"A","active":true,"scale":2,'
        '"rect":{"x":1,"y":2,"width":800,"height":600}}]');
    expect(sway.single.grimRegion, '1,2 800x600');
    expect(parseWaylandMonitors('bozuk'), isEmpty);
  });

  test('MJPEG kareleri parça parça gelse de ayrılır', () {
    final frame = [0xff, 0xd8, 1, 2, 0xff, 0, 3, 0xff, 0xd9];
    final stream = [9, 9, ...frame, ...frame, ...frame];
    for (final size in [1, 2, 3, 7, stream.length]) {
      final splitter = JpegSplitter();
      final out = <Uint8List>[];
      for (var i = 0; i < stream.length; i += size) {
        out.addAll(splitter.add(stream.sublist(
            i, i + size > stream.length ? stream.length : i + size)));
      }
      expect(out, [frame, frame, frame], reason: 'parça $size');
    }
  });

  group('bağlantı', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('mami'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('ortak anahtar, komut listesi ve yeni adresi bulma', () async {
      final pc = Stores(Directory('${dir.path}/pc'));
      final phone = Stores(Directory('${dir.path}/tel'));
      pc.commands.items.add(
          CustomCommand(id: '1', phrase: 'oyun modu', run: 'gizli-komut'));
      var pcKey = const SharedKey('pc-anahtari', 5);
      var phoneKey = SharedKey.none;
      final host = LinkHost(pc,
          onItem: (_) {},
          onSynced: () async {},
          keys: KeySync(() async => pcKey, (k) async => pcKey = k));
      final key = PairingInfo.newKey();
      String? raw;
      final server = LinkServer(key, (r) async {
        final reply = await host.handle(r);
        raw = jsonEncode(reply);
        return reply;
      });
      await server.start(port: 0, address: InternetAddress.loopbackIPv4);
      addTearDown(server.stop);

      var scans = 0;
      // Koddaki adres artık geçersiz; tarama doğru adresi bulur.
      final client = LinkClient(PairingInfo(['127.0.0.9'], server.port, key),
          timeout: const Duration(seconds: 1), discover: (_) async {
        scans++;
        return ['127.0.0.1'];
      });
      final guest = LinkGuest(phone, client, File('${dir.path}/temel.json'),
          keys: KeySync(() async => phoneKey, (k) async => phoneKey = k));
      await guest.sync();
      expect(phoneKey.value, 'pc-anahtari');
      expect(guest.pcCommands, ['oyun modu']);
      expect(raw, isNot(contains('gizli-komut')));

      // Telefonda daha sonra değiştirilen anahtar bilgisayara geçer.
      phoneKey = const SharedKey('yeni', 9);
      await guest.sync();
      expect(pcKey.value, 'yeni');
      // Silme de iki tarafa yansır.
      pcKey = const SharedKey('', 12);
      await guest.sync();
      expect(phoneKey.value, '');
      expect(scans, 1, reason: 'bulunan adres hatırlanır');
    });

    test('alt ağ taraması açık portu bulur', () async {
      final server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      addTearDown(server.close);
      expect(await scanSubnet(['10.255.255.1'], 1,
          timeout: const Duration(milliseconds: 100)), isEmpty);
    });
  });

  test('iletilen cümle Gemini yerine bilgisayara gider', () async {
    final dir = Directory.systemTemp.createTempSync('mami');
    addTearDown(() => dir.deleteSync(recursive: true));
    final c = AssistantController(
        stores: Stores(dir),
        gemini: GeminiClient(),
        research: ResearchService(),
        apiKey: () async => '',
        model: () => geminiDefaultModel,
        speaker: _Silent(),
        device: _Device(),
        scheduler: _Silent(),
        confirm: (_) async => false);
    c.remoteVoice = (t) => t == 'oyun modu' ? Future.value('Gönderildi.') : null;
    await c.send('oyun modu');
    expect(c.current!.messages.last.text, 'Gönderildi.');
    expect(
        await c.performAction(const DeviceAction(ActionType.openUrl, 'a.com'),
            confirmed: true),
        'açıldı');
  });
}

class _Silent implements Speaker, ReminderScheduler {
  @override
  Future<void> speak(String text) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> schedule(Reminder r) async {}
  @override
  Future<void> cancel([Reminder? r]) async {}
}

class _Device implements DeviceControl {
  @override
  Set<ActionType> get supported => {ActionType.openUrl};
  @override
  Future<String> run(DeviceAction action) async => 'açıldı';
}
