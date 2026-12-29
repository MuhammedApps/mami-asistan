enum Role { user, assistant }

class Attachment {
  const Attachment({required this.name, required this.mime, required this.path});
  final String name;
  final String mime;
  final String path;

  Map<String, Object?> toJson() => {'name': name, 'mime': mime, 'path': path};
  factory Attachment.fromJson(Map<String, dynamic> j) => Attachment(
      name: j['name'] as String,
      mime: j['mime'] as String,
      path: j['path'] as String);
}

class Source {
  const Source(this.title, this.url);
  final String title;
  final String url;

  Map<String, Object?> toJson() => {'title': title, 'url': url};
  factory Source.fromJson(Map<String, dynamic> j) =>
      Source(j['title'] as String, j['url'] as String);
}

class ChatMessage {
  ChatMessage({
    required this.role,
    required this.text,
    required this.time,
    this.attachment,
    this.sources = const [],
    this.isError = false,
    this.isPrivate = false,
  });

  final Role role;
  String text;
  final DateTime time;
  final Attachment? attachment;
  List<Source> sources;

  /// Hata/bilgi mesajları modele geri gönderilmez.
  bool isError;

  /// Bildirim içeriği gibi: modele ve eşleşen cihaza gönderilmez.
  bool isPrivate;

  Map<String, Object?> toJson() => {
        'role': role.name,
        'text': text,
        'time': time.toIso8601String(),
        if (attachment != null) 'attachment': attachment!.toJson(),
        if (sources.isNotEmpty)
          'sources': [for (final s in sources) s.toJson()],
        if (isError) 'error': true,
        if (isPrivate) 'private': true,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        role: Role.values.byName(j['role'] as String),
        text: j['text'] as String,
        time: DateTime.parse(j['time'] as String),
        attachment: j['attachment'] == null
            ? null
            : Attachment.fromJson(j['attachment'] as Map<String, dynamic>),
        sources: [
          for (final s in (j['sources'] as List? ?? const []))
            Source.fromJson(s as Map<String, dynamic>)
        ],
        isError: j['error'] == true,
        isPrivate: j['private'] == true,
      );
}

class Conversation {
  Conversation({required this.id, required this.title, required this.messages});
  final String id;
  String title;
  final List<ChatMessage> messages;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'messages': [for (final m in messages) m.toJson()],
      };
  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'] as String,
        title: j['title'] as String,
        messages: [
          for (final m in j['messages'] as List)
            ChatMessage.fromJson(m as Map<String, dynamic>)
        ],
      );
}

class Task {
  Task({required this.id, required this.title, this.note = '', this.progress = 0});
  final String id;
  String title;
  String note;
  int progress; // 0..100
  bool get done => progress >= 100;

  Map<String, Object?> toJson() =>
      {'id': id, 'title': title, 'note': note, 'progress': progress};
  factory Task.fromJson(Map<String, dynamic> j) => Task(
      id: j['id'] as String,
      title: j['title'] as String,
      note: j['note'] as String? ?? '',
      progress: j['progress'] as int? ?? 0);
}

class Reminder {
  Reminder({required this.id, required this.text, required this.at, this.fired = false});
  final String id;
  final String text;
  final DateTime at;
  bool fired;

  Map<String, Object?> toJson() =>
      {'id': id, 'text': text, 'at': at.toIso8601String(), 'fired': fired};
  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
      id: j['id'] as String,
      text: j['text'] as String,
      at: DateTime.parse(j['at'] as String),
      fired: j['fired'] == true);
}

/// Kullanıcının kalıcı hafızası: "fact" (beni hatırla) veya "note" (not).
class MemoryItem {
  MemoryItem({required this.id, required this.text, this.isNote = false});
  final String id;
  final String text;
  final bool isNote;

  Map<String, Object?> toJson() => {'id': id, 'text': text, 'note': isNote};
  factory MemoryItem.fromJson(Map<String, dynamic> j) => MemoryItem(
      id: j['id'] as String,
      text: j['text'] as String,
      isNote: j['note'] == true);
}

/// Bilgisayarda tanımlanan sesli komut: söylenen cümle → kabuk komutu.
/// Yalnızca bilgisayarda saklanır; telefona yalnızca cümleler gider.
class CustomCommand {
  CustomCommand({required this.id, required this.phrase, required this.run});
  final String id;
  final String phrase;
  final String run;

  Map<String, Object?> toJson() => {'id': id, 'phrase': phrase, 'run': run};
  factory CustomCommand.fromJson(Map<String, dynamic> j) => CustomCommand(
      id: j['id'] as String,
      phrase: j['phrase'] as String,
      run: j['run'] as String);
}

int _idCounter = 0;
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_idCounter++}';
