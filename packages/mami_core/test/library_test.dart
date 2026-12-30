import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError('başarısız: $name');
}

Future<void> main() async {
  check(parseBookLine('1. **Hayvan Çiftliği** - George Orwell')!.title ==
      'Hayvan Çiftliği', 'ad');
  check(parseBookLine('Suç ve Ceza – Dostoyevski')!.author == 'Dostoyevski',
      'yazar');
  check(parseBookLine('   ') == null, 'boş');

  final shelf = [Book(id: '1', title: 'Dune')];
  final found = parseRecommendations(
      'İşte öneriler:\n- Dune - Frank Herbert\n- Vakıf - Isaac Asimov\n'
      '- Vakıf - Isaac Asimov\n', shelf);
  check(found.length == 1 && found.single.title == 'Vakıf', 'öneri');
  check(summaryPrompt(shelf.single).contains('"Dune"'), 'özet isteği');

  final picture = List.filled(2000, 7);
  http.Response image() => http.Response.bytes(picture, 200,
      headers: {'content-type': 'image/jpeg'});
  final google = CoverService(client: MockClient((r) async {
    if (r.url.path == '/books/v1/volumes') {
      return http.Response(
          jsonEncode({
            'items': [
              {
                'volumeInfo': {
                  'imageLinks': {'thumbnail': 'http://books.google.com/k'}
                }
              }
            ]
          }),
          200);
    }
    check(r.url.scheme == 'https', 'kapak https');
    return image();
  }));
  check((await google.fetch('Dune', ''))!.length == 2000, 'google kapağı');
  final fallback = CoverService(client: MockClient((r) async {
    if (r.url.host == 'www.googleapis.com') return http.Response('', 429);
    if (r.url.path == '/search.json') {
      return http.Response('{"docs":[{"cover_i":5}]}', 200);
    }
    return image();
  }));
  check(await fallback.fetch('Dune', 'Herbert') != null, 'yedek kaynak');
  final none =
      CoverService(client: MockClient((_) async => http.Response('', 500)));
  check(await none.fetch('Yok', '') == null, 'kapak yok');

  final dir = await Directory.systemTemp.createTemp('mami_kitap');
  try {
    final stores = Stores(dir);
    stores.books.items
        .add(Book(id: '2', title: 'Vakıf', summary: 'ö', notes: ['not']));
    await stores.books.save();
    final again = Stores(dir);
    await again.load();
    check(again.books.items.single.notes.single == 'not', 'kayıt');

    final backup = await createBackup(stores, 'parola123');
    final empty = Stores(Directory('${dir.path}/yeni'));
    final result = await restoreBackup(empty, backup, 'parola123');
    check(result.added == 1 && empty.books.items.single.summary == 'ö',
        'yedek');
  } finally {
    await dir.delete(recursive: true);
  }
  print('library: tamam');
}
