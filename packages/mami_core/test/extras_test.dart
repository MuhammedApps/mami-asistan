import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 29, 12);

  test('hava durumu cümleleri', () {
    WeatherCommand w(String s) => parseCommand(s, now) as WeatherCommand;
    expect(w('hava nasıl').cities, isEmpty);
    expect(w("Ankara'da hava nasıl?").cities, ['Ankara']);
    expect(w('yarın izmirde hava nasıl olacak').tomorrow, isTrue);
    expect(w('izmirde hava durumu').cities, ['izmir', 'izmirde']);
    expect(w('yarın yağmur yağacak mı').tomorrow, isTrue);
    expect((parseCommand('şehrim ankara', now) as SetCityCommand).city, 'Ankara');
    for (final s in ['hava', 'hava kirliliği nedir', 'bana hava atma']) {
      expect(parseCommand(s, now), isNull, reason: s);
    }
  });

  test('hava durumu yanıtı', () async {
    final service = WeatherService(client: MockClient((request) async {
      final body = request.url.host.startsWith('geocoding')
          ? {
              'results': [
                {'name': 'Ankara', 'latitude': 39.9, 'longitude': 32.8}
              ]
            }
          : {
              'current': {'temperature_2m': 3.4, 'weather_code': 0},
              'daily': {
                'weather_code': [0, 71],
                'temperature_2m_min': [-2, -4],
                'temperature_2m_max': [6, 1],
                'precipitation_probability_max': [10, 80],
              }
            };
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    }));
    expect(await service.report(['ankara']),
        'Ankara: şu an 3 derece, açık. Bugün en düşük -2, en yüksek 6 derece, yağış olasılığı yüzde 10.');
    expect(await service.report(['ankara'], tomorrow: true),
        contains('yarın: karlı'));
  });

  test('durdurma ve sohbeti bitirme sözleri', () {
    for (final s in ['dur', 'Sus', 'hey mami dur', 'evet mami sus']) {
      expect(isStopPhrase(s), isTrue, reason: s);
    }
    expect(isStopPhrase('durum raporu hazır'), isFalse);
    expect(isStopPhrase('otobüs nerede dur'), isFalse);
    expect(endsConversation('tamam bu kadar'), isTrue);
    expect(endsConversation('saat kaç'), isFalse);
  });

  test('yedek parolayla açılır, kişisel bilgiler şifreli yazılır', () async {
    final dir = await Directory.systemTemp.createTemp('mami');
    addTearDown(() => dir.delete(recursive: true));
    final key = PairingInfo.newKey();
    final a = Stores(Directory('${dir.path}/a'), vault: Vault(() async => key));
    await a.load();
    a.memory.items.add(MemoryItem(id: '1', text: 'Adım Muhammed'));
    await a.memory.save();
    final disk = await File('${dir.path}/a/hafiza.json').readAsBytes();
    expect(Vault.isSealed(disk), isTrue);

    final bytes = await createBackup(a, 'gizli123');
    expect(latin1.decode(bytes), isNot(contains('Muhammed')));
    final b = Stores(Directory('${dir.path}/b'));
    await b.load();
    await expectLater(restoreBackup(b, bytes, 'yanlis1'),
        throwsA(isA<BackupException>()));
    expect((await restoreBackup(b, bytes, 'gizli123')).added, 1);
    expect((await restoreBackup(b, bytes, 'gizli123')).added, 0);
    expect(b.memory.items.single.text, 'Adım Muhammed');
  });

  test('kasa yoksa bilgiler kaybolmaz', () async {
    final dir = await Directory.systemTemp.createTemp('mami');
    addTearDown(() => dir.delete(recursive: true));
    final a = Stores(dir, vault: Vault(() async => null));
    await a.load();
    a.memory.items.add(MemoryItem(id: '1', text: 'kalıcı'));
    await a.memory.save();
    final b = Stores(dir, vault: Vault(() async => null));
    await b.load();
    expect(b.memory.items.single.text, 'kalıcı');
  });

  test('bildirim ve özet cümleleri', () {
    expect((parseCommand('mesajlarımı oku', now) as ReadNotificationsCommand)
        .messagesOnly, isTrue);
    expect(parseCommand('bildirimler neler', now), isA<ReadNotificationsCommand>());
    expect(parseCommand('günlük özet', now), isA<BriefingCommand>());
    expect(parseCommand('bu kitabın özetini yaz', now), isNull);
    expect(fileScore('rapor', 'Rapor.pdf'), 3);
    expect(fileScore('rapor', 'rapor.apk'), 0);
  });

  test('dosya yerinde şifrelenir ve okunur; bildirim yanıtı eşitlenmez', () async {
    final dir = await Directory.systemTemp.createTemp('mami');
    addTearDown(() => dir.delete(recursive: true));
    final key = PairingInfo.newKey();
    final vault = Vault(() async => key);
    final file = await File('${dir.path}/a.txt').writeAsString('gizli not');
    await vault.protectFile(file);
    await vault.protectFile(file);
    expect(Vault.isSealed(await file.readAsBytes()), isTrue);
    expect(utf8.decode(await vault.readFile(file.path)), 'gizli not');

    final chat = Conversation(id: 'c', title: 't', messages: [
      ChatMessage(role: Role.user, text: 'mesajlarımı oku', time: now),
      ChatMessage(role: Role.assistant, text: 'Ali: kod 123', time: now, isPrivate: true),
    ]);
    expect(jsonEncode(chatJson(chat)), isNot(contains('kod 123')));
  });
}
