import 'package:mami_core/mami_core.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError('FAIL: $name');
  print('ok $name');
}

void main() {
  final now = DateTime(2027);
  check(parseCommand('maillerimi oku', now) is MailCommand, 'mail');
  check(parseCommand('yazdır', now) is PrintCommand, 'yazdır');
  check(parseCameraAsk('fare modunu aç') == CameraAsk.mouse, 'fare');
  check(parseCameraAsk('fare modunu kapat') == CameraAsk.close, 'fare kapat');
  check(parseCameraAsk('sağ tıkla') == CameraAsk.rightClick, 'sağ tık');
  final head = MailClient.parseHead([
    '* 1 FETCH (BODY[HEADER.FIELDS (FROM SUBJECT)] {90}',
    'From: =?UTF-8?B?QXnFn2U=?= <a@b.com>',
    'Subject: =?UTF-8?Q?Toplant=C4=B1_saati?=',
    ')',
  ]);
  check(head.from == 'Ayşe' && head.subject == 'Toplantı saati', 'başlık');
  final messages = altMessages([
    {'role': 'model', 'parts': [{'text': 'a'}]}
  ], 's');
  check(messages.last['role'] == 'assistant', 'geçmiş');
}
