import 'package:flutter/material.dart';

/// Yanıtlardaki basit Markdown: başlık, madde, **kalın**, `kod` ve kod bloğu.
/// Tek seçilebilir metin olarak çizilir.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      SelectableText.rich(TextSpan(children: markdownSpans(text)));
}

const _code = TextStyle(fontFamily: 'monospace', fontSize: 13);
const _bold = TextStyle(fontWeight: FontWeight.w700);
final _inline = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');

List<TextSpan> markdownSpans(String text) {
  final spans = <TextSpan>[];
  var inCode = false;
  var first = true;
  for (var line in text.split('\n')) {
    if (line.trimLeft().startsWith('```')) {
      inCode = !inCode;
      continue;
    }
    if (!first) spans.add(const TextSpan(text: '\n'));
    first = false;
    if (inCode) {
      spans.add(TextSpan(text: line, style: _code));
      continue;
    }
    final heading = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(line);
    if (heading != null) {
      spans.add(TextSpan(
          text: heading[1]!.replaceAll('**', ''),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)));
      continue;
    }
    line = line.replaceFirstMapped(
        RegExp(r'^(\s*)[-*]\s+'), (m) => '${m[1]}• ');
    var at = 0;
    for (final m in _inline.allMatches(line)) {
      if (m.start > at) spans.add(TextSpan(text: line.substring(at, m.start)));
      spans.add(TextSpan(
          text: m[1] ?? m[2], style: m[1] != null ? _bold : _code));
      at = m.end;
    }
    if (at < line.length) spans.add(TextSpan(text: line.substring(at)));
  }
  return spans;
}
