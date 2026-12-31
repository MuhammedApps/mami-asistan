import 'dart:io';
import 'dart:typed_data';

import 'package:mami_core/mami_core.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError('başarısız: $name');
}

Future<void> main() async {
  double s(String spoken, String name, [List<String> extra = const []]) =>
      appScore(spoken, [name], extra);
  check(s("Firefox'u", 'Firefox Web Browser') > 0, 'ek');
  check(s('firefoxu', 'Firefox') > 0, 'kesmesiz ek');
  check(s('chrome', 'Google Chrome') > 0, 'kelime');
  check(s('impress', 'LibreOffice Impress') > 0, 'I harfi');
  check(s('you tube', 'YouTube') > 0, 'boşluk');
  check(s('tarayıcı', 'Firefox', ['Web Tarayıcı']) > 0, 'tür adı');
  check(s('terminal', 'Konsole') > 0, 'takma ad');
  check(s('hesap makinesini', 'Hesap Makinesi') > 0, 'belirtme');
  check(s('spotify', 'Steam') == 0, 'ilgisiz');
  check(s('spotify', 'Spotify') > s('spotify', 'Spotify Yardımcısı'), 'tam');

  for (final t in ['bilgisayarı aç', 'Bilgisayar aç', 'bilgisayarımı uyandır']) {
    check(isPowerOnRequest(t), t);
  }
  for (final t in ['bilgisayar firefox aç', 'bilgisayar nedir', 'aç']) {
    check(!isPowerOnRequest(t), t);
  }

  check(stripPcPrefix('bilgisayar firefox aç') == 'firefox aç', 'eksiz');
  check(stripPcPrefix('Bilgisayardan müziği durdur') == 'müziği durdur', 'dan');
  check(stripPcPrefix('bilgisayar mühendisliği nedir') == null, 'soru');

  final packet = magicPacket('aa:bb:cc:dd:ee:0f');
  check(packet.length == 102 && packet[0] == 255 && packet[6] == 0xaa, 'paket');
  check(!isMac('00:00:00:00:00:00') && !isMac('x'), 'geçersiz mac');

  final listener = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final got = listener
      .where((e) => e == RawSocketEvent.read)
      .map((_) => listener.receive()?.data)
      .firstWhere((d) => d != null);
  await sendWake(['aa:bb:cc:dd:ee:0f'], [],
      port: listener.port, broadcast: '127.0.0.1');
  final Uint8List? data = await got.timeout(const Duration(seconds: 2));
  check(data?.length == 102, 'gönderim');
  listener.close();

  final code = PairingInfo(['192.168.1.5'], 47821, PairingInfo.newKey(),
          macs: ['aa:bb:cc:dd:ee:0f'])
      .encode();
  check(PairingInfo.parse(code).macs.single == 'aa:bb:cc:dd:ee:0f', 'kod');
  print('apps: tamam');
}
