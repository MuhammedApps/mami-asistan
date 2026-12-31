/// Kapalı ya da uyuyan bilgisayarı yerel ağdan uyandırma (Wake-on-LAN).
library;

import 'voice_commands.dart';
import 'dart:io';
import 'dart:typed_data';

final _mac = RegExp(r'^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$');

bool isMac(String value) =>
    _mac.hasMatch(value) && value.replaceAll(RegExp('[0:-]'), '').isNotEmpty;

/// 6 bayt 0xFF, ardından 16 kez MAC adresi.
Uint8List magicPacket(String mac) {
  if (!isMac(mac)) throw const FormatException('Geçersiz MAC adresi.');
  final bytes = [
    for (final part in mac.split(RegExp('[:-]'))) int.parse(part, radix: 16)
  ];
  return Uint8List.fromList([
    ...List.filled(6, 0xff),
    for (var i = 0; i < 16; i++) ...bytes,
  ]);
}

/// Bilgisayarın fiziksel ağ kartlarının adresleri (Linux).
Future<List<String>> localMacs([String root = '/sys/class/net']) async {
  final found = <String>[];
  final dir = Directory(root);
  if (!await dir.exists()) return found;
  await for (final entry in dir.list(followLinks: false)) {
    // Sanal arayüzlerde "device" bağlantısı yoktur.
    if (!await Directory('${entry.path}/device').exists()) continue;
    try {
      final mac = (await File('${entry.path}/address').readAsString()).trim();
      if (isMac(mac)) found.add(mac);
    } on FileSystemException {
      continue;
    }
  }
  return found;
}

/// Sinyali genel ve [hosts] adreslerinin /24 yayın adresine gönderir.
Future<int> sendWake(List<String> macs, List<String> hosts,
    {int port = 9, String broadcast = '255.255.255.255'}) async {
  final targets = {
    broadcast,
    for (final h in hosts)
      // Yerel ağ adresleri; Tailscale (100.x) yayın desteklemez.
      if (RegExp(r'^(192\.168|10\.|172\.(1[6-9]|2\d|3[01])\.)').hasMatch(h))
        '${h.substring(0, h.lastIndexOf('.'))}.255',
  };
  var sent = 0;
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    socket.broadcastEnabled = true;
    for (var i = 0; i < 3; i++) {
      for (final mac in macs.where(isMac)) {
        for (final target in targets) {
          try {
            if (socket.send(
                    magicPacket(mac), InternetAddress(target), port) >
                0) {
              sent++;
            }
          } on SocketException {
            continue;
          }
        }
      }
    }
  } finally {
    socket.close();
  }
  return sent;
}

/// "bilgisayarı aç", "bilgisayar aç", "bilgisayarımı uyandır".
bool isPowerOnRequest(String text) => RegExp(
        r'^(?:mami )?bilgisayar(?:ı|ımı)? (?:aç|uyandır|çalıştır)(?:ır mısın)?$')
    .hasMatch(text
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .toLowerCase()
        .replaceAll(RegExp(r'[?.!,]+$'), '')
        .trim());

/// "kilidi aç", "bilgisayarın kilit ekranını aç".
bool isUnlockRequest(String text) => RegExp(
        r'^(bilgisayar(in|da)? )?(kilidi|kilidini|kilit ekranini) ac$')
    .hasMatch(normalizeSpeech(text));

/// "bilgisayarı kilitle".
bool isLockRequest(String text) =>
    RegExp(r'^(bilgisayari|bilgisayar|bilgisayarda ekrani) kilitle$')
        .hasMatch(normalizeSpeech(text));
