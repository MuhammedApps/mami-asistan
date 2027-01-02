/// Brain Map: sohbet, not, görev, hatırlatıcı, belge ve kitapları ortak
/// kelimelere göre bağlayan basit grafik (anlamsal değil, kelime eşleşmesi).
library;

import 'extras.dart';
import 'stores.dart';
import 'turkish.dart';

enum NodeKind {
  chat('Sohbet'),
  note('Not / bilgi'),
  task('Görev'),
  reminder('Hatırlatıcı'),
  document('Belge'),
  book('Kitap');

  const NodeKind(this.label);
  final String label;
}

class BrainNode {
  BrainNode(this.id, this.kind, this.title, this.words);
  final String id;
  final NodeKind kind;
  final String title;
  final Set<String> words;
}

class BrainLink {
  const BrainLink(this.a, this.b, this.reason, {this.manual = false});
  final String a;
  final String b;
  final String reason;
  final bool manual;
}

class BrainGraph {
  const BrainGraph(this.nodes, this.links);
  final List<BrainNode> nodes;
  final List<BrainLink> links;

  List<BrainNode> search(String query) {
    final q = trLower(query.trim());
    if (q.isEmpty) return nodes;
    return [
      for (final n in nodes)
        if (trLower(n.title).contains(q) || n.words.any((w) => w.startsWith(q)))
          n
    ];
  }
}

/// Kullanıcının elle yaptığı düzeltme: 'hide' (düğüm), 'cut' veya 'link'.
class BrainEdit {
  const BrainEdit(this.type, this.a, [this.b = '']);
  final String type;
  final String a;
  final String b;

  bool between(String x, String y) =>
      (a == x && b == y) || (a == y && b == x);

  Map<String, Object?> toJson() => {'type': type, 'a': a, 'b': b};
  factory BrainEdit.fromJson(Map<String, dynamic> j) =>
      BrainEdit(j['type'] as String, j['a'] as String, j['b'] as String? ?? '');
}

const _stop = {
  've', 'veya', 'ile', 'için', 'bir', 'bu', 'şu', 'çok', 'daha', 'gibi', 'ama',
  'nasıl', 'nedir', 'neden', 'hangi', 'kadar', 'sonra', 'önce', 'olan', 'olarak',
  'bana', 'benim', 'senin', 'mami', 'efendim', 'lütfen', 'dosya', 'dosyayı',
  'incele', 'özetle', 'söyle', 'yaz', 'yap', 'var', 'yok', 'evet', 'hayır',
  'görev', 'hatırlat', 'saat', 'bugün', 'yarın', 'merhaba', 'teşekkür',
};

/// Türkçe ekler için kaba kök: ilk 6 harf.
Set<String> keywords(String text) => {
      for (final w in trLower(text).split(RegExp(r'[^a-zçğıöşü0-9]+')))
        if (w.length >= 4 && !_stop.contains(w) && int.tryParse(w) == null)
          w.length > 6 ? w.substring(0, 6) : w
    };

BrainGraph buildBrain(Stores s, List<BrainEdit> edits,
    {int limit = 60, Map<String, List<double>> vectors = const {}}) {
  String short(String t) => t.length > 40 ? '${t.substring(0, 40)}…' : t;
  final nodes = <BrainNode>[];
  final fixed = <BrainLink>[];
  void add(String id, NodeKind kind, String title, String text) =>
      nodes.add(BrainNode(id, kind, short(title), keywords(text)));

  for (final t in s.tasks.items) {
    add('task:${t.id}', NodeKind.task, t.title, '${t.title} ${t.note}');
  }
  for (final m in s.memory.items) {
    add('note:${m.id}', NodeKind.note, m.text, m.text);
  }
  for (final r in s.reminders.items) {
    add('reminder:${r.id}', NodeKind.reminder, r.text, r.text);
  }
  for (final b in s.books.items) {
    add('book:${b.id}', NodeKind.book, b.title,
        '${b.title} ${b.author} ${b.notes.join(' ')}');
  }
  final documents = <String>{};
  for (final c in s.chats.items.take(30)) {
    final mine = c.messages
        .where((m) => m.role.name == 'user' && !m.isPrivate)
        .map((m) => m.text)
        .join(' ');
    add('chat:${c.id}', NodeKind.chat, c.title, '${c.title} $mine');
    for (final m in c.messages) {
      final file = m.attachment;
      if (file == null) continue;
      final id = 'document:${file.name}';
      if (documents.add(id)) {
        add(id, NodeKind.document, file.name, file.name);
      }
      if (!fixed.any((l) => l.a == 'chat:${c.id}' && l.b == id)) {
        fixed.add(BrainLink('chat:${c.id}', id, 'Bu sohbete eklenen dosya'));
      }
    }
  }

  final hidden = {for (final e in edits) if (e.type == 'hide') e.a};
  nodes.removeWhere((n) => hidden.contains(n.id));
  final shown = nodes.take(limit).toList();
  final ids = {for (final n in shown) n.id};

  final links = <BrainLink>[...fixed];
  // Her yerde geçen kelimeler bağ sayılmaz.
  final count = <String, int>{};
  for (final n in shown) {
    for (final w in n.words) {
      count[w] = (count[w] ?? 0) + 1;
    }
  }
  for (var i = 0; i < shown.length; i++) {
    for (var j = i + 1; j < shown.length; j++) {
      final common = shown[i]
          .words
          .intersection(shown[j].words)
          .where((w) => count[w]! <= 6)
          .toList();
      if (common.length >= 2 ||
          (common.length == 1 && common.first.length >= 6)) {
        links.add(BrainLink(shown[i].id, shown[j].id,
            'Ortak kelime: ${common.take(4).join(', ')}'));
      }
    }
  }
  // Anlam bağları: her düğüm için en yakın iki komşu.
  for (final n in shown) {
    final v = vectors[n.id];
    if (v == null) continue;
    final near = [
      for (final o in shown)
        if (o != n && vectors[o.id] != null)
          (o.id, cosine(v, vectors[o.id]!))
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (id, score) in near.take(2)) {
      if (score < .82 ||
          links.any((l) =>
              (l.a == n.id && l.b == id) || (l.a == id && l.b == n.id))) {
        continue;
      }
      links.add(BrainLink(n.id, id, 'Anlamca yakın (%${(score * 100).round()})'));
    }
  }
  links.removeWhere((l) =>
      edits.any((e) => e.type == 'cut' && e.between(l.a, l.b)));
  for (final e in edits) {
    if (e.type == 'link' && !links.any((l) => e.between(l.a, l.b))) {
      links.add(BrainLink(e.a, e.b, 'Siz bağladınız', manual: true));
    }
  }
  links.removeWhere((l) => !ids.contains(l.a) || !ids.contains(l.b));
  return BrainGraph(shown, links);
}
