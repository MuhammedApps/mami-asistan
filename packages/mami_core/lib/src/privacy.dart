/// Gizlilik Kalkanı: yapay zekâya gidecek metinde hassas bilgi arar, gizler ve
/// yapılan gönderim/işlemleri (içerik olmadan) kaydeder.
library;

enum SensitiveKind {
  apiKey('API anahtarı / parola'),
  email('E-posta adresi'),
  iban('IBAN'),
  card('Kart numarası'),
  identity('TC kimlik numarası'),
  phone('Telefon numarası'),
  address('Adres');

  const SensitiveKind(this.label);
  final String label;
}

class Finding {
  const Finding(this.kind, this.start, this.end, this.value);
  final SensitiveKind kind;
  final int start;
  final int end;
  final String value;
}

final _patterns = <SensitiveKind, RegExp>{
  SensitiveKind.apiKey: RegExp(
      r'(AIza[0-9A-Za-z_\-]{20,}|gsk_[0-9A-Za-z]{20,}|xai-[0-9A-Za-z]{20,}|'
      r'sk-[0-9A-Za-z_\-]{20,}|gh[pousr]_[0-9A-Za-z]{20,}|'
      r'(?<=(?:[şŞ]ifrem|[pP]arolam|[şŞ]ifre|[pP]arola|[pP]assword)\s?:\s{0,3})[^\s,;]{4,})',
      caseSensitive: false),
  SensitiveKind.email: RegExp(r'[\w.+\-]+@[\w\-]+(\.[\w\-]+)+'),
  SensitiveKind.iban:
      RegExp(r'\bTR\d{2}( ?\d{4}){5} ?\d{2}\b', caseSensitive: false),
  SensitiveKind.card: RegExp(r'\b(\d{4}[ \-]?){3}\d{4}\b'),
  SensitiveKind.identity: RegExp(r'\b[1-9]\d{10}\b'),
  SensitiveKind.phone: RegExp(
      r'(?<![\d])(\+90[ \-]?|0)?\(?5\d{2}\)?[ \-]?\d{3}[ \-]?\d{2}[ \-]?\d{2}(?![\d])'),
  // Yalnızca "mahalle/sokak … no" biçimindeki açık adresler yakalanır.
  SensitiveKind.address: RegExp(
      r'([A-ZÇĞİÖŞÜa-zçğıöşü0-9]+ ){0,3}(mahallesi|mah\.|sokağı|sokak|sok\.|sk\.|'
      r'caddesi|cad\.|bulvarı)[^\n]{0,60}?(no|daire)\s*[:.]?\s*\d+[^\s,.;]*',
      caseSensitive: false),
};

/// Bulunanlar metindeki sıraya göre; çakışanlardan ilki tutulur.
List<Finding> findSensitive(String text) {
  final found = <Finding>[];
  for (final entry in _patterns.entries) {
    for (final m in entry.value.allMatches(text)) {
      if (found.any((f) => m.start < f.end && m.end > f.start)) continue;
      found.add(Finding(entry.key, m.start, m.end, m[0]!));
    }
  }
  return found..sort((a, b) => a.start.compareTo(b.start));
}

String maskSensitive(String text) {
  var out = text;
  for (final f in findSensitive(text).reversed) {
    out = out.replaceRange(f.start, f.end, '[${f.kind.label} gizlendi]');
  }
  return out;
}

/// Gönderim onayı için arayüze verilen bilgi.
class Outgoing {
  const Outgoing(
      {required this.provider,
      required this.text,
      required this.findings,
      this.attachment,
      this.preview = ''});
  final String provider;
  final String text;
  final List<Finding> findings;

  /// Gönderilecek dosyanın adı.
  final String? attachment;

  /// Metin dosyasının baş kısmı; ikili dosyalarda boş.
  final String preview;
}

enum Consent { send, sendMasked, cancel }

class AuditEntry {
  AuditEntry(this.time, this.what);
  final DateTime time;

  /// İçerik ve anahtar ASLA yazılmaz; yalnızca ne yapıldığı.
  final String what;

  Map<String, Object?> toJson() =>
      {'time': time.toIso8601String(), 'what': what};
  factory AuditEntry.fromJson(Map<String, dynamic> j) =>
      AuditEntry(DateTime.parse(j['time'] as String), j['what'] as String);
}

const auditLimit = 300;
