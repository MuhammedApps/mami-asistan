/// Sohbet geçmişi: iki cihaz arasında birleştirme.
library;

import 'models.dart';
import 'stores.dart';

/// Mesajlar yalnızca eklenir; bu yüzden iki kopyanın birleşimi her zaman
/// doğrudur. Aynı mesaj zamanı ve sahibiyle tanınır.
String _messageId(ChatMessage m) =>
    '${m.time.microsecondsSinceEpoch}:${m.role.name}';

/// İçerik aynıysa aynı özet. Henüz yazılmakta olan boş yanıt sayılmaz.
String chatDigest(Conversation c) {
  var count = 0, length = 0, last = 0;
  for (final m in c.messages) {
    if (m.text.isEmpty || m.isPrivate) continue;
    count++;
    length += m.text.length;
    final t = m.time.microsecondsSinceEpoch;
    if (t > last) last = t;
  }
  return '$count:$length:$last';
}

Map<String, String> chatDigests(Stores s) =>
    {for (final c in s.chats.items) c.id: chatDigest(c)};

/// Gönderilecek kopya: boş (yarım) yanıtlar atlanır.
Map<String, Object?> chatJson(Conversation c) => {
      'id': c.id,
      'title': c.title,
      'messages': [
        for (final m in c.messages)
          if (m.text.isNotEmpty && !m.isPrivate) m.toJson()
      ],
    };

DateTime _started(Conversation c) =>
    c.messages.isEmpty ? DateTime(0) : c.messages.first.time;

/// Diğer cihazdan gelen sohbetleri yerindeki nesneleri koruyarak ekler.
/// Silinmiş olanlar geri gelmez. Bir şey değiştiyse true.
Future<bool> mergeChats(Stores s, Iterable<Object?> incoming) async {
  final gone = {for (final d in s.deletedChats.items) d};
  var changed = false;
  for (final raw in incoming) {
    final other = Conversation.fromJson((raw as Map).cast());
    if (gone.contains(other.id) || other.messages.isEmpty) continue;
    final mine = s.chats.items.where((c) => c.id == other.id).firstOrNull;
    if (mine == null) {
      s.chats.items.add(other);
      changed = true;
      continue;
    }
    final known = {for (final m in mine.messages) _messageId(m): m};
    for (final m in other.messages) {
      final local = known[_messageId(m)];
      if (local == null) {
        mine.messages.add(m);
        changed = true;
      } else if (m.text.length > local.text.length) {
        local.text = m.text;
        changed = true;
      }
    }
    mine.messages.sort((a, b) => a.time.compareTo(b.time));
  }
  if (changed) {
    s.chats.items.sort((a, b) => _started(b).compareTo(_started(a)));
    await s.chats.save();
  }
  return changed;
}

/// Sohbetleri siler ve silindiklerini diğer cihaza bildirmek için saklar.
Future<void> deleteChats(Stores s, Iterable<String> ids) async {
  final gone = ids.toSet();
  if (gone.isEmpty) return;
  final known = s.deletedChats.items.toSet();
  final fresh = gone.difference(known);
  final before = s.chats.items.length;
  s.chats.items.removeWhere((c) => gone.contains(c.id));
  if (fresh.isNotEmpty) {
    s.deletedChats.items.addAll(fresh);
    await s.deletedChats.save();
  }
  if (s.chats.items.length != before) await s.chats.save();
}
