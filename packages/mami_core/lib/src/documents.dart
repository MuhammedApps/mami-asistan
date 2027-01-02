import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Gemini'ye satır içi gönderim için güvenli üst sınır.
const maxAttachmentBytes = 14 * 1024 * 1024;

const _mimeByExt = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'wav': 'audio/wav',
  'mp3': 'audio/mp3',
  'm4a': 'audio/mp4',
  'ogg': 'audio/ogg',
  'mp4': 'video/mp4',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'txt': 'text/plain',
  'md': 'text/markdown',
  'csv': 'text/csv',
  'json': 'application/json',
  'xml': 'text/xml',
  'html': 'text/html',
  'yaml': 'text/plain',
  'yml': 'text/plain',
  'log': 'text/plain',
  'dart': 'text/plain',
  'py': 'text/plain',
  'js': 'text/plain',
  'ts': 'text/plain',
  'java': 'text/plain',
  'kt': 'text/plain',
  'c': 'text/plain',
  'h': 'text/plain',
  'cpp': 'text/plain',
  'rs': 'text/plain',
  'go': 'text/plain',
  'sh': 'text/plain',
};

List<String> get supportedExtensions => _mimeByExt.keys.toList();

String? mimeForName(String name) =>
    _mimeByExt[name.split('.').last.toLowerCase()];

bool isTextMime(String mime) =>
    mime.startsWith('text/') || mime == 'application/json';

/// DOCX içindeki paragrafları çevrimdışı olarak düz metne çevirir.
String docxToText(Uint8List bytes) {
  final entry = ZipDecoder().decodeBytes(bytes).findFile('word/document.xml');
  if (entry == null) throw const FormatException('Geçerli bir DOCX değil.');
  var xml = utf8.decode(entry.content);
  xml = xml
      .replaceAll(RegExp(r'</w:p>'), '\n')
      .replaceAll(RegExp(r'<w:tab\s*/>'), '\t')
      .replaceAll(RegExp(r'<w:br\s*/>'), '\n');
  final out = StringBuffer();
  // Yalnızca <w:t> metinleri ve eklediğimiz boşluklar alınır.
  final re = RegExp(r'<w:t(?:\s[^>]*)?>([^<]*)</w:t>|([\n\t])');
  for (final m in re.allMatches(xml)) {
    out.write(m[1] ?? m[2]);
  }
  return out
      .toString()
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&')
      .trim();
}

/// Ekli dosyayı Gemini "part" biçimine çevirir.
Map<String, dynamic> attachmentPart(String name, String mime, Uint8List bytes) {
  if (bytes.length > maxAttachmentBytes) {
    throw const FormatException('Dosya 14 MB sınırını aşıyor.');
  }
  if (mime.endsWith('wordprocessingml.document')) {
    return {'text': 'Belge "$name":\n${docxToText(bytes)}'};
  }
  if (isTextMime(mime)) {
    return {'text': 'Dosya "$name":\n${utf8.decode(bytes, allowMalformed: true)}'};
  }
  return {
    'inlineData': {'mimeType': mime, 'data': base64Encode(bytes)}
  };
}
