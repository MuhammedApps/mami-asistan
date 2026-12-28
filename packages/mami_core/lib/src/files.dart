import 'dart:io';

import 'turkish.dart';

/// Açılmasına izin verilen türler; program ve betikler bilerek yoktur.
const openableExtensions = {
  'pdf', 'doc', 'docx', 'odt', 'rtf', 'txt', 'md', 'xls', 'xlsx', 'ods', 'csv',
  'ppt', 'pptx', 'odp', 'epub', 'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp',
  'mp3', 'wav', 'ogg', 'flac', 'm4a', 'mp4', 'mkv', 'webm', 'avi', 'mov', //
};

List<Directory> userFolders(String home) => [
      for (final name in const [
        'Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos', //
        'Masaüstü', 'Belgeler', 'İndirilenler', 'Resimler', 'Müzik', 'Videolar',
      ])
        Directory('$home/$name')
    ];

List<String> _words(String s) => trLower(s)
    .split(RegExp(r'[\s._\-()\[\],]+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// Ada en iyi uyan dosyalar, en yenisi başta. Gizli klasörlere bakılmaz.
Future<List<File>> findFiles(String name, List<Directory> roots,
    {int depth = 4, int limit = 20000}) async {
  final wanted = _words(name);
  if (wanted.isEmpty) return const [];
  final phrase = wanted.join(' ');
  var best = 0;
  var seen = 0;
  final found = <(File, DateTime)>[];

  Future<void> walk(Directory dir, int level) async {
    final List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } on FileSystemException {
      return;
    }
    for (final entry in entries) {
      if (++seen > limit) return;
      final base = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (base.startsWith('.')) continue;
      if (entry is Directory) {
        if (level < depth) await walk(entry, level + 1);
        continue;
      }
      final dot = base.lastIndexOf('.');
      if (entry is! File || dot < 0) continue;
      final extension = base.substring(dot + 1).toLowerCase();
      if (!openableExtensions.contains(extension)) continue;
      final stem = _words(base.substring(0, dot)).join(' ');
      final full = _words(base);
      final score = stem == phrase || full.join(' ') == phrase
          ? 3
          : stem.startsWith(phrase)
              ? 2
              : wanted.every((w) => full.any((f) => f.startsWith(w)))
                  ? 1
                  : 0;
      if (score == 0 || score < best) continue;
      if (score > best) found.clear();
      best = score;
      found.add((entry, (await entry.stat()).modified));
    }
  }

  for (final root in roots) {
    await walk(root, 0);
  }
  found.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final f in found) f.$1];
}

/// "başlık\nISO zaman" değerinden bir saatlik Google Takvim bağlantısı.
Uri? googleCalendarUrl(String value) {
  final i = value.indexOf('\n');
  final at = i < 0 ? null : DateTime.tryParse(value.substring(i + 1).trim());
  if (at == null) return null;
  String stamp(DateTime t) =>
      '${t.year}${two(t.month)}${two(t.day)}T${two(t.hour)}${two(t.minute)}00';
  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': value.substring(0, i),
    'dates': '${stamp(at)}/${stamp(at.add(const Duration(hours: 1)))}',
  });
}
