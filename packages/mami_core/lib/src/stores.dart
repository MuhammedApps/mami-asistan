import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// Cihazda tek bir JSON dosyasında tutulan liste. Yazma atomiktir
/// (geçici dosya + yeniden adlandırma); bozuk dosya yedeklenir.
class JsonList<T> {
  JsonList(this.file, this._fromJson, this._toJson);

  final File file;
  final T Function(Map<String, dynamic>) _fromJson;
  final Map<String, Object?> Function(T) _toJson;
  final List<T> items = [];
  Future<void> _pending = Future.value();

  Future<void> load() async {
    items.clear();
    if (!await file.exists()) return;
    try {
      final data = jsonDecode(await file.readAsString()) as List;
      items.addAll(data.map((e) => _fromJson(e as Map<String, dynamic>)));
    } catch (_) {
      items.clear();
      await file.rename('${file.path}.bozuk');
    }
  }

  /// Ardışık kayıtlar sıraya alınır; son durum diske yazılır.
  Future<void> save() {
    final text = jsonEncode([for (final i in items) _toJson(i)]);
    return _pending = _pending.catchError((_) {}).then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(file.path);
    });
  }
}

class Stores {
  Stores(Directory dir)
      : chats = JsonList(File('${dir.path}/sohbetler.json'),
            Conversation.fromJson, (c) => c.toJson()),
        tasks = JsonList(
            File('${dir.path}/gorevler.json'), Task.fromJson, (t) => t.toJson()),
        reminders = JsonList(File('${dir.path}/hatirlaticilar.json'),
            Reminder.fromJson, (r) => r.toJson()),
        memory = JsonList(File('${dir.path}/hafiza.json'), MemoryItem.fromJson,
            (m) => m.toJson()),
        commands = JsonList(File('${dir.path}/komutlar.json'),
            CustomCommand.fromJson, (c) => c.toJson());

  final JsonList<Conversation> chats;
  final JsonList<Task> tasks;
  final JsonList<Reminder> reminders;
  final JsonList<MemoryItem> memory;
  final JsonList<CustomCommand> commands;

  Future<void> load() async {
    await Future.wait([
      chats.load(),
      tasks.load(),
      reminders.load(),
      memory.load(),
      commands.load(),
    ]);
  }
}
