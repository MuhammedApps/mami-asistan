import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'history.dart';
import 'library.dart';
import 'models.dart';
import 'stores.dart';

const _magic = [0x4d, 0x41, 0x4d, 0x49, 0x59]; // "MAMIY"

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<SecretKey> _key(String password, List<int> salt) =>
    Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 100000, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

/// Bilgiler, notlar, görevler, hatırlatıcılar ve sohbetler parola ile
/// şifrelenir. API anahtarı ve eşleştirme bilgisi yedeğe GİRMEZ.
Future<List<int>> createBackup(Stores s, String password) async {
  if (password.length < 6) {
    throw const BackupException('Parola en az 6 karakter olmalı.');
  }
  final data = jsonEncode({
    'memory': [for (final m in s.memory.items) m.toJson()],
    'tasks': [for (final t in s.tasks.items) t.toJson()],
    'reminders': [for (final r in s.reminders.items) r.toJson()],
    'chats': [for (final c in s.chats.items) chatJson(c)],
    'books': [for (final b in s.books.items) b.toJson()],
  });
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final box = await AesGcm.with256bits()
      .encrypt(utf8.encode(data), secretKey: await _key(password, salt));
  return [..._magic, ...salt, ...box.concatenation()];
}

/// Yedektekileri ekler; hiçbir şeyi silmez. Daha önce silinmiş sohbetler
/// geri gelmez. Eklenen hatırlatıcıları döndürür (bildirimleri kurulsun diye).
Future<({int added, List<Reminder> reminders})> restoreBackup(
    Stores s, List<int> bytes, String password) async {
  if (bytes.length < 50 ||
      List.generate(5, (i) => bytes[i] == _magic[i]).contains(false)) {
    throw const BackupException('Bu bir MAMI yedek dosyası değil.');
  }
  final Map<String, dynamic> data;
  try {
    final clear = await AesGcm.with256bits().decrypt(
        SecretBox.fromConcatenation(bytes.sublist(21),
            nonceLength: 12, macLength: 16),
        secretKey: await _key(password, bytes.sublist(5, 21)));
    data = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  } catch (_) {
    throw const BackupException('Parola yanlış veya dosya bozuk.');
  }

  var added = 0;
  List<T> merge<T>(List<T> mine, String name,
      T Function(Map<String, dynamic>) read, String Function(T) id) {
    final known = {for (final i in mine) id(i)};
    final fresh = [
      for (final j in data[name] as List? ?? const [])
        read((j as Map).cast<String, dynamic>())
    ].where((i) => !known.contains(id(i))).toList();
    mine.addAll(fresh);
    added += fresh.length;
    return fresh;
  }

  merge(s.memory.items, 'memory', MemoryItem.fromJson, (m) => m.id);
  merge(s.tasks.items, 'tasks', Task.fromJson, (t) => t.id);
  final reminders =
      merge(s.reminders.items, 'reminders', Reminder.fromJson, (r) => r.id);
  merge(s.books.items, 'books', Book.fromJson, (b) => b.id);
  final chats = s.chats.items.length;
  await mergeChats(s, data['chats'] as List? ?? const []);
  added += s.chats.items.length - chats;
  await Future.wait(
      [
    s.memory.save(),
    s.tasks.save(),
    s.reminders.save(),
    s.books.save()
  ]);
  return (added: added, reminders: reminders);
}
