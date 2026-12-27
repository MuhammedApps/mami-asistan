import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mami_core/mami_core.dart';
import 'package:mami_core/vosk.dart';
import 'package:test/test.dart';

void main() {
  test('cümlelere bölme', () {
    expect(splitSentences('Merhaba. Nasılsın? İyiyim\nGörüşürüz'),
        ['Merhaba.', 'Nasılsın?', 'İyiyim', 'Görüşürüz']);
    expect(splitSentences('aaaa bbbb cccc', limit: 9), ['aaaa bbbb', 'cccc']);
    expect(splitSentences('  '), isEmpty);
  });

  test('kamera kareleri şifreli bağlantıdan geçer ve durdurulabilir', () async {
    final dir = Directory.systemTemp.createTempSync('mami');
    addTearDown(() => dir.deleteSync(recursive: true));
    final got = <List<int>>[];
    var accept = true;
    final host = LinkHost(Stores(dir),
        onItem: (_) {},
        onSynced: () async {},
        onFrame: (f) {
          got.add(f);
          return accept;
        });
    final key = PairingInfo.newKey();
    final server = LinkServer(key, host.handle);
    await server.start(port: 0, address: InternetAddress.loopbackIPv4);
    addTearDown(server.stop);
    final client =
        LinkClient(PairingInfo(['127.0.0.1'], server.port, key));
    Future<Object?> send(List<int> bytes) async =>
        (await client.call({'frame': base64Encode(bytes)}))['stop'];
    expect(await send([1, 2, 3]), false);
    accept = false;
    expect(await send(Uint8List(0)), true);
    expect(got, [
      [1, 2, 3],
      <int>[]
    ]);
  });

  // Gerçek kitaplık ve model derleme sunucusunda bulunur.
  final library = Platform.environment['MAMI_VOSK_LIB'];
  final model = Platform.environment['MAMI_VOSK_MODEL'];
  test('Vosk kitaplığı: hatalı model anlaşılır hata verir', () {
    expect(() => VoskRecognizer.open(library!, '/yok'),
        throwsA(isA<VoskError>()));
  }, skip: library == null ? 'libvosk yok' : false);

  test('Vosk kitaplığı: gerçek modelle ses işlenir', () {
    final r = VoskRecognizer.open(library!, model!);
    addTearDown(r.close);
    var heard = r.accept(Uint8List(3200));
    for (var i = 0; i < 20; i++) {
      heard = r.accept(Uint8List(3200));
    }
    expect(heard.text, isEmpty);
    final wav = Platform.environment['MAMI_TEST_WAV'];
    if (wav != null) {
      // 44 baytlık başlık atlanır.
      final pcm = File(wav).readAsBytesSync().sublist(44);
      final words = <String>[];
      for (var i = 0; i < pcm.length; i += 3200) {
        final h = r.accept(Uint8List.sublistView(
            pcm, i, i + 3200 > pcm.length ? pcm.length : i + 3200));
        if (h.isFinal && h.text.isNotEmpty) words.add(h.text);
      }
      for (var i = 0; i < 20; i++) {
        final h = r.accept(Uint8List(3200));
        if (h.isFinal && h.text.isNotEmpty) words.add(h.text);
      }
      // ignore: avoid_print
      print('TANINAN: ${words.join(' | ')}');
      expect(words, isNotEmpty);
    }
  }, skip: model == null ? 'model yok' : false);
}
