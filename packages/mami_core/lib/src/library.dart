/// Kitaplık: kayıt biçimi ve modele sorulan metinler.
class Book {
  Book(
      {required this.id,
      required this.title,
      this.author = '',
      this.summary = '',
      List<String>? notes})
      : notes = notes ?? [];

  final String id;
  final String title;
  final String author;
  String summary;
  final List<String> notes;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'summary': summary,
        'notes': notes,
      };

  factory Book.fromJson(Map<String, dynamic> j) => Book(
      id: j['id'] as String,
      title: j['title'] as String,
      author: j['author'] as String? ?? '',
      summary: j['summary'] as String? ?? '',
      notes: [...(j['notes'] as List? ?? const []).cast<String>()]);
}

/// "Kitap adı - Yazar" girişini ayırır. Ad boşsa null.
({String title, String author})? parseBookLine(String line) {
  final clean = line
      .replaceFirst(RegExp(r'^\s*(?:[-*•]|\d+[.)])\s+'), '')
      .replaceAll('**', '')
      .trim();
  final parts = clean.split(RegExp(r'\s+[-–—|]\s+'));
  final title = parts.first.replaceAll(RegExp('^["“]+|["”]+\$'), '').trim();
  if (title.isEmpty) return null;
  return (title: title, author: parts.skip(1).join(' - ').trim());
}

/// Model yanıtından en çok beş öneri; zaten raftakiler atlanır.
List<({String title, String author})> parseRecommendations(
    String reply, Iterable<Book> shelf) {
  final known = {for (final b in shelf) b.title.toLowerCase()};
  return [
    for (final line in reply.split('\n'))
      if (line.contains(RegExp(r'\s[-–—|]\s'))) parseBookLine(line)
  ]
      .whereType<({String title, String author})>()
      .where((b) => known.add(b.title.toLowerCase()))
      .take(5)
      .toList();
}

String summaryPrompt(Book book) =>
    '"${book.title}"${book.author.isEmpty ? '' : ' (${book.author})'} '
    'kitabının ana fikirlerini Türkçe, kendi cümlelerinle, en çok 5 kısa '
    'madde olarak özetle. Kitaptan alıntı yapma. Kitabı tanımıyorsan '
    'uydurma, "Bu kitabı tanımıyorum." yaz.';

String recommendPrompt(Iterable<Book> shelf) => shelf.isEmpty
    ? 'Okumaya başlamak için 5 kitap öner. Yalnızca her satıra '
        '"Kitap adı - Yazar" yaz.'
    : 'Rafımdaki kitaplar: ${shelf.take(30).map((b) => b.title).join(', ')}. '
        'Bunlara benzer, gerçekten var olan 5 kitap daha öner. Yalnızca her '
        'satıra "Kitap adı - Yazar" yaz.';
