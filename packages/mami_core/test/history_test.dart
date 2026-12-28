import 'dart:convert';
import 'dart:io';

import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

Conversation chat(String id, List<String> texts, [int start = 0]) =>
    Conversation(id: id, title: 'Başlık $id', messages: [
      for (var i = 0; i < texts.length; i++)
        ChatMessage(
            role: i.isEven ? Role.user : Role.assistant,
            text: texts[i],
            time: DateTime(2027, 1, 1, 12, start + i))
    ]);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('mami'));
  tearDown(() => dir.deleteSync(recursive: true));

  final key = PairingInfo.newKey();
  File file() => File('${dir.path}/sohbetler.json');

  test('geçmiş diskte şifreli durur ve geri okunur', () async {
    final s = Stores(dir, vault: Vault(() async => key));
    await s.load();
    s.chats.items.add(chat('a', ['çok gizli konu', 'yanıt']));
    await s.chats.save();
    final bytes = file().readAsBytesSync();
    expect(Vault.isSealed(bytes), isTrue);
    expect(latin1.decode(bytes), isNot(contains('gizli')));
    final again = Stores(dir, vault: Vault(() async => key));
    await again.load();
    expect(again.chats.items.single.messages.first.text, 'çok gizli konu');
  });

  test('eski düz metin geçmiş ilk açılışta şifrelenir', () async {
    final old = Stores(dir);
    old.chats.items.add(chat('a', ['eski gizli']));
    await old.chats.save();
    final s = Stores(dir, vault: Vault(() async => key));
    await s.load();
    expect(s.chats.items, hasLength(1));
    expect(Vault.isSealed(file().readAsBytesSync()), isTrue);
  });

  test('kasa yoksa diske yazılmaz, kilitli dosyanın üzerine yazılmaz', () async {
    final none = Stores(dir, vault: Vault(() async => null));
    await none.load();
    none.chats.items.add(chat('a', ['x']));
    await none.chats.save();
    expect(file().existsSync(), isFalse);
    expect(none.chats.memoryOnly, isTrue);

    final s = Stores(dir, vault: Vault(() async => key));
    s.chats.items.add(chat('a', ['saklı']));
    await s.chats.save();
    final before = file().readAsBytesSync();
    String? available;
    final locked = Stores(dir, vault: Vault(() async => available));
    await locked.load();
    expect(locked.chats.locked, isTrue);
    available = key; // Kasa sonradan açılsa bile bu oturumda yazılmaz.
    await locked.chats.save();
    expect(file().readAsBytesSync(), before);
  });

  test('iki cihazın geçmişi birleşir, silme iki tarafa yansır', () async {
    final pc = Stores(Directory('${dir.path}/pc'));
    final phone = Stores(Directory('${dir.path}/tel'));
    pc.chats.items.add(chat('pc', ['bilgisayardan', 'tamam']));
    phone.chats.items.add(chat('tel', ['telefondan', 'olur'], 10));
    final host = LinkHost(pc, onItem: (_) {}, onSynced: () async {});
    final code = PairingInfo.newKey();
    final server = LinkServer(code, host.handle);
    await server.start(port: 0, address: InternetAddress.loopbackIPv4);
    addTearDown(server.stop);
    final guest = LinkGuest(
        phone,
        LinkClient(PairingInfo(['127.0.0.1'], server.port, code)),
        File('${dir.path}/temel.json'));

    List<String> ids(Stores s) => [for (final c in s.chats.items) c.id];
    await guest.sync();
    expect(ids(pc), ['tel', 'pc']);
    expect(ids(phone), ['tel', 'pc']);

    // Aynı sohbete iki tarafta da mesaj eklenirse ikisi de korunur.
    final onPc = pc.chats.items.firstWhere((c) => c.id == 'pc');
    final onPhone = phone.chats.items.firstWhere((c) => c.id == 'pc');
    onPc.messages.add(ChatMessage(
        role: Role.user, text: 'pc ek', time: DateTime(2027, 1, 1, 13)));
    onPhone.messages.add(ChatMessage(
        role: Role.user, text: 'tel ek', time: DateTime(2027, 1, 1, 14)));
    await guest.sync();
    for (final c in [onPc, onPhone]) {
      expect([for (final m in c.messages) m.text],
          ['bilgisayardan', 'tamam', 'pc ek', 'tel ek']);
    }

    await deleteChats(phone, ['pc']);
    await guest.sync();
    expect(ids(pc), ['tel']);
    await deleteChats(pc, ['tel']);
    await guest.sync();
    expect(ids(phone), isEmpty);
    await guest.sync();
    expect(ids(pc), isEmpty);
  });
}
