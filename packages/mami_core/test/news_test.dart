import 'package:mami_core/mami_core.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError('FAIL: $name');
  print('ok $name');
}

void main() {
  const xml = '<rss><title>Kanal</title><item><title>Bir &amp; iki</title>'
      '</item><item><title><![CDATA[Üç]]></title></item></rss>';
  check(NewsService.parseHeadlines(xml, 5).join('|') == 'Bir & iki|Üç', 'rss');
  check(parseCommand('özet geç', DateTime(2027)) is BriefingCommand, 'özet');
}
