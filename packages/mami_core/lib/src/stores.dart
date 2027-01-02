import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import 'brain.dart';
import 'extras.dart';
import 'library.dart';
import 'models.dart';
import 'privacy.dart';
import 'routines.dart';

/// Dosyayı AES-256-GCM ile şifreler. [key] base64url 32 bayt; güvenli kasa
/// kullanılamıyorsa null döner ve dosyaya HİÇBİR ŞEY yazılmaz.
class Vault {
  Vault(this.key);
  final Future<String?> Function() key;

  static const _magic = [0x4d, 0x41, 0x4d, 0x49, 0x31]; // "MAMI1"
  static final _aes = AesGcm.with256bits();

  static bool isSealed(List<int> bytes) =>
      bytes.length > _magic.length &&
      List.generate(_magic.length, (i) => bytes[i] == _magic[i])
          .every((ok) => ok);

  Future<List<int>> seal(String text, String key) =>
      sealBytes(utf8.encode(text), key);

  Future<List<int>> sealBytes(List<int> data, String key) async {
    final box = await _aes.encrypt(data,
        secretKey: SecretKey(base64Url.decode(key)));
    return [..._magic, ...box.concatenation()];
  }

  Future<String> open(List<int> bytes, String key) async =>
      utf8.decode(await openBytes(bytes, key));

  /// Eklenen dosyayı okur; şifreliyse açar.
  Future<List<int>> readFile(String path) async {
    final bytes = await File(path).readAsBytes();
    if (!isSealed(bytes)) return bytes;
    final secret = await key();
    if (secret == null) {
      throw const FileSystemException('Şifreli dosya için kasa açılamadı.');
    }
    return openBytes(bytes, secret);
  }

  /// Dosyayı yerinde şifreler; kasa yoksa olduğu gibi kalır.
  Future<void> protectFile(File file) async {
    final secret = await key();
    if (secret == null) return;
    final bytes = await file.readAsBytes();
    if (isSealed(bytes)) return;
    final modified = await file.lastModified();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(await sealBytes(bytes, secret), flush: true);
    await tmp.rename(file.path);
    await file.setLastModified(modified);
  }

  Future<List<int>> openBytes(List<int> bytes, String key) =>
      _aes.decrypt(
        SecretBox.fromConcatenation(bytes.sublist(_magic.length),
            nonceLength: 12, macLength: 16),
        secretKey: SecretKey(base64Url.decode(key)));
}

/// Cihazda tek bir JSON dosyasında tutulan liste. Yazma atomiktir
/// (geçici dosya + yeniden adlandırma); bozuk dosya yedeklenir.
class JsonList<T> {
  JsonList(this.file, this._fromJson, this._toJson,
      {this.vault, this.plainFallback = false});

  /// Güvenli kasa yoksa kayıt kaybolmasın diye düz metin yazılır.
  final bool plainFallback;

  /// Doluysa dosya şifreli tutulur.
  final Vault? vault;

  /// Şifreli dosyanın anahtarına ulaşılamadı: üzerine yazılmaz.
  bool locked = false;

  /// Güvenli kasa yoksa kayıtlar yalnızca bellekte kalır.
  bool memoryOnly = false;

  final File file;
  final T Function(Map<String, dynamic>) _fromJson;
  final Map<String, Object?> Function(T) _toJson;
  final List<T> items = [];
  Future<void> _pending = Future.value();

  Future<void> load() async {
    items.clear();
    locked = false;
    final secret = await vault?.key();
    memoryOnly = vault != null && secret == null && !plainFallback;
    if (!await file.exists()) return;
    try {
      final bytes = await file.readAsBytes();
      final sealed = vault != null && Vault.isSealed(bytes);
      if (sealed && secret == null) {
        locked = true;
        return;
      }
      final text = sealed
          ? await vault!.open(bytes, secret!)
          : utf8.decode(bytes);
      final data = jsonDecode(text) as List;
      items.addAll(data.map((e) => _fromJson(e as Map<String, dynamic>)));
      // Eski sürümün düz metin dosyası hemen şifrelenir.
      if (vault != null && !sealed && secret != null) await save();
    } catch (_) {
      items.clear();
      await file.rename('${file.path}.bozuk');
    }
  }

  /// Ardışık kayıtlar sıraya alınır; son durum diske yazılır.
  Future<void> save() {
    final text = jsonEncode([for (final i in items) _toJson(i)]);
    return _pending = _pending.catchError((_) {}).then((_) async {
      List<int> bytes = utf8.encode(text);
      final guard = vault;
      if (guard != null) {
        final secret = await guard.key();
        if (locked || (secret == null && !plainFallback)) return;
        if (secret != null) bytes = await guard.seal(text, secret);
      }
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
    });
  }
}

class Stores {
  /// [vault] verilirse sohbetler, bilgiler, görevler ve hatırlatıcılar
  /// şifreli saklanır.
  Stores(Directory dir, {Vault? vault})
      : chats = JsonList(File('${dir.path}/sohbetler.json'),
            Conversation.fromJson, (c) => c.toJson(),
            vault: vault),
        deletedChats = JsonList(File('${dir.path}/silinen_sohbetler.json'),
            (j) => j['id'] as String, (id) => {'id': id}),
        tasks = JsonList(
            File('${dir.path}/gorevler.json'), Task.fromJson, (t) => t.toJson(),
            vault: vault, plainFallback: true),
        reminders = JsonList(File('${dir.path}/hatirlaticilar.json'),
            Reminder.fromJson, (r) => r.toJson(),
            vault: vault, plainFallback: true),
        memory = JsonList(File('${dir.path}/hafiza.json'), MemoryItem.fromJson,
            (m) => m.toJson(),
            vault: vault, plainFallback: true),
        books = JsonList(
            File('${dir.path}/kitaplar.json'), Book.fromJson, (b) => b.toJson(),
            vault: vault, plainFallback: true),
        commands = JsonList(File('${dir.path}/komutlar.json'),
            CustomCommand.fromJson, (c) => c.toJson()),
        audit = JsonList(File('${dir.path}/islem_gecmisi.json'),
            AuditEntry.fromJson, (a) => a.toJson()),
        brain = JsonList(File('${dir.path}/brain_duzenleme.json'),
            BrainEdit.fromJson, (e) => e.toJson()),
        routines = JsonList(File('${dir.path}/otomasyonlar.json'),
            Routine.fromJson, (r) => r.toJson(),
            vault: vault, plainFallback: true),
        projects = JsonList(File('${dir.path}/projeler.json'), Project.fromJson,
            (p) => p.toJson(),
            vault: vault, plainFallback: true);

  final JsonList<Conversation> chats;
  final JsonList<String> deletedChats;
  final JsonList<Task> tasks;
  final JsonList<Reminder> reminders;
  final JsonList<MemoryItem> memory;
  final JsonList<Book> books;
  final JsonList<CustomCommand> commands;
  final JsonList<AuditEntry> audit;
  final JsonList<BrainEdit> brain;
  final JsonList<Routine> routines;
  final JsonList<Project> projects;

  Future<void> load() async {
    await Future.wait([
      chats.load(),
      deletedChats.load(),
      tasks.load(),
      reminders.load(),
      memory.load(),
      commands.load(),
      books.load(),
      audit.load(),
      brain.load(),
      routines.load(),
      projects.load(),
    ]);
  }
}
