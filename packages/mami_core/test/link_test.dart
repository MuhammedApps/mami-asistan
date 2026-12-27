import 'dart:io';

import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late Stores pc, phone;
  late LinkHost host;
  late LinkServer server;
  late LinkGuest guest;
  final received = <Map<String, dynamic>>[];
  final key = PairingInfo.newKey();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mami_link');
    pc = Stores(Directory('${dir.path}/pc'));
    phone = Stores(Directory('${dir.path}/tel'));
    received.clear();
    host = LinkHost(pc, onItem: received.add, onSynced: () async {});
    server = LinkServer(key, host.handle);
    await server.start(port: 0, address: InternetAddress.loopbackIPv4);
    guest = LinkGuest(
        phone,
        LinkClient(PairingInfo(['127.0.0.1'], server.port, key)),
        File('${dir.path}/tel/temel.json'));
  });
  tearDown(() async {
    await server.stop();
    await dir.delete(recursive: true);
  });

  test('eşleştirme kodu gidiş dönüş; bozuk kod reddedilir', () {
    final code = PairingInfo(['192.168.1.5', '10.0.0.2'], 47821, key).encode();
    final info = PairingInfo.parse(code);
    expect(info.hosts, ['192.168.1.5', '10.0.0.2']);
    expect(info.key, key);
    for (final bad in ['merhaba', 'mami://pair?h=&p=1&k=$key', 'mami://pair?h=1.2.3.4&p=1&k=kisa']) {
      expect(() => PairingInfo.parse(bad), throwsA(isA<LinkException>()));
    }
  });

  test('iki yönlü eşitleme, düzenleme ve silme', () async {
    pc.tasks.items.add(Task(id: 'a', title: 'PC görevi'));
    phone.tasks.items.add(Task(id: 'b', title: 'Telefon görevi'));
    await guest.sync();
    expect(pc.tasks.items.map((t) => t.id).toSet(), {'a', 'b'});
    expect(phone.tasks.items.map((t) => t.id).toSet(), {'a', 'b'});

    pc.tasks.items.firstWhere((t) => t.id == 'b').progress = 70;
    phone.tasks.items.removeWhere((t) => t.id == 'a');
    await guest.sync();
    expect(pc.tasks.items.single.id, 'b');
    expect(phone.tasks.items.single.progress, 70);
  });

  test('metin iki yöne iletilir', () async {
    host.outbox.add({'type': 'text', 'value': 'PC’den selam'});
    final got = await guest.sync([
      {'type': 'text', 'value': 'telefondan selam'}
    ]);
    expect(got.single['value'], 'PC’den selam');
    expect(received.single['value'], 'telefondan selam');
    expect(await guest.sync(), isEmpty);
  });

  test('yanlış anahtar reddedilir ve veri sızmaz', () async {
    pc.tasks.items.add(Task(id: 'a', title: 'gizli'));
    final intruder = LinkGuest(
        phone,
        LinkClient(
            PairingInfo(['127.0.0.1'], server.port, PairingInfo.newKey())),
        File('${dir.path}/tel/x.json'));
    await expectLater(intruder.sync(), throwsA(isA<LinkException>()));
    expect(phone.tasks.items, isEmpty);
  });

  test('bilgisayar kapalıysa açık hata', () async {
    await server.stop();
    await expectLater(guest.sync(), throwsA(isA<LinkException>()));
  });

  test('"bilgisayarda ... aç" uzak komut olur', () {
    final c = parseCommand('Bilgisayarda youtube.com aç', DateTime(2026));
    expect((c! as RemoteCommand).action.value, 'https://youtube.com');
    expect(parseCommand('bilgisayarda neler yapabilirim', DateTime(2026)), isNull);
  });
}
