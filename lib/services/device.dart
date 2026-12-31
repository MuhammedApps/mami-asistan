import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';
import 'package:url_launcher/url_launcher.dart';

const _safeSchemes = {'http', 'https', 'mailto', 'tel'};

Future<String> _openUrl(String value) async {
  final uri = Uri.tryParse(value.contains(':') ? value : 'https://$value');
  if (uri == null || !_safeSchemes.contains(uri.scheme)) {
    return 'Güvenli olmayan veya geçersiz adres açılmadı.';
  }
  return await launchUrl(uri, mode: LaunchMode.externalApplication)
      ? 'Adres açıldı.'
      : 'Adres açılamadı.';
}

class AndroidDevice implements DeviceControl {
  static const _channel = MethodChannel('mami/device');

  @override
  Set<ActionType> get supported => ActionType.values.toSet();

  /// Kullanıcının seçtiği klasörde ada göre arar.
  Future<String> _openFile(String name) async {
    if (name.trim().isEmpty) {
      return 'Hangi dosyayı açayım? Örneğin "rapor dosyasını aç" deyin.';
    }
    final files = await _channel.invokeListMethod<Map>('listFiles');
    if (files == null) {
      return 'Önce Ayarlar > İzinler > Dosya klasörü bölümünden bir klasör seçin.';
    }
    final ranked = [
      for (final f in files) (score: fileScore(name, '${f['name']}'), file: f)
    ].where((r) => r.score > 0).toList()
      ..sort((a, b) => a.score != b.score
          ? b.score - a.score
          : (b.file['modified'] as int).compareTo(a.file['modified'] as int));
    if (ranked.isEmpty) return '"$name" adlı dosya bulunamadı.';
    final file = ranked.first.file;
    return await _channel.invokeMethod<String>('viewFile', {
          'uri': file['uri'],
          'mime': file['mime'],
          'name': file['name'],
        }) ??
        'Tamam.';
  }

  static Future<List<({String app, String title, String text, bool message})>?>
      notifications() async {
    final list = await _channel.invokeListMethod<Map>('notifications');
    if (list == null) return null;
    return [
      for (final n in list)
        (
          app: '${n['app']}',
          title: '${n['title']}',
          text: '${n['text']}',
          message: n['message'] == true
        )
    ];
  }

  Future<String> _openApp(String name) async {
    final apps = await _channel.invokeListMethod<Map>('listApps') ?? const [];
    Map? best;
    var score = 0.0;
    for (final app in apps) {
      final s = appScore(name, ['${app['label']}'],
          ['${app['package']}'.split('.').last]);
      if (s > score) {
        score = s;
        best = app;
      }
    }
    if (best == null) return '"$name" adlı uygulama bulunamadı.';
    return await _channel.invokeMethod<String>(
            'openPackage', {'value': '${best['package']}'}) ??
        'Tamam.';
  }

  @override
  Future<String> run(DeviceAction a) async {
    switch (a.type) {
      case ActionType.openUrl:
        return _openUrl(a.value);
      case ActionType.openApp:
        return _openApp(a.value);
      case ActionType.openFile:
        return _openFile(a.value);
      case ActionType.copyText:
        await Clipboard.setData(ClipboardData(text: a.value));
        return 'Panoya kopyalandı.';
      default:
        try {
          return await _channel.invokeMethod<String>(
                  a.type.name, {'value': a.value}) ??
              'Tamam.';
        } on PlatformException catch (e) {
          return e.message ?? 'İşlem yapılamadı.';
        }
    }
  }
}

class LinuxDevice implements DeviceControl {
  @override
  Set<ActionType> get supported => const {
        ActionType.openUrl,
        ActionType.openApp,
        ActionType.setVolume,
        ActionType.copyText,
        ActionType.openSettings,
        ActionType.whatsapp,
        ActionType.media,
        ActionType.navigate,
        ActionType.calendar,
        ActionType.openFile,
      };

  static Future<bool> _try(String exe, List<String> args) async {
    try {
      return (await Process.run(exe, args)).exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  @override
  Future<String> run(DeviceAction a) async {
    switch (a.type) {
      case ActionType.openUrl:
        return _openUrl(a.value);
      case ActionType.copyText:
        await Clipboard.setData(ClipboardData(text: a.value));
        return 'Panoya kopyalandı.';
      case ActionType.setVolume:
        final v = (int.tryParse(a.value) ?? -1);
        if (v < 0 || v > 100) return 'Ses düzeyi 0-100 arasında olmalı.';
        if (await _try(
                'wpctl', ['set-volume', '@DEFAULT_AUDIO_SINK@', '$v%']) ||
            await _try('pactl', ['set-sink-volume', '@DEFAULT_SINK@', '$v%'])) {
          return 'Ses düzeyi %$v yapıldı.';
        }
        return 'Ses ayarlanamadı (wpctl veya pactl gerekli).';
      case ActionType.openSettings:
        for (final exe in const [
          'gnome-control-center',
          'systemsettings',
          'cinnamon-settings',
          'xfce4-settings-manager',
          'mate-control-center',
        ]) {
          if (await _try('which', [exe])) {
            await Process.start(exe, const [], mode: ProcessStartMode.detached);
            return 'Ayarlar açıldı.';
          }
        }
        return 'Ayarlar uygulaması bulunamadı.';
      case ActionType.openApp:
        final id = await findDesktopId(a.value, desktopDirs());
        if (id == null) return '"${a.value}" adlı uygulama bulunamadı.';
        return await _try('gtk-launch', [id])
            ? '${a.value} açıldı.'
            : 'Uygulama açılamadı (gtk-launch gerekli).';
      case ActionType.whatsapp:
        // Bilgisayarda rehber yok: kişi WhatsApp Web'de seçilir.
        final i = a.value.indexOf('\n');
        final message = i < 0 ? '' : a.value.substring(i + 1);
        await _openUrl(Uri.https('wa.me', '/', {'text': message}).toString());
        return 'WhatsApp açıldı; kişiyi seçip gönderin.';
      case ActionType.media:
        if (!const {'play', 'pause', 'next', 'previous'}.contains(a.value)) {
          return 'Bilinmeyen müzik komutu.';
        }
        return await _try('playerctl', [a.value])
            ? 'Tamam.'
            : 'Müzik kontrol edilemedi (playerctl kurulu ve bir oynatıcı açık olmalı).';
      case ActionType.navigate:
        await _openUrl(Uri.https('www.google.com', '/maps/dir/',
            {'api': '1', 'destination': a.value}).toString());
        return 'Yol tarifi açıldı: ${a.value}';
      case ActionType.calendar:
        final url = googleCalendarUrl(a.value);
        if (url == null) return 'Tarih anlaşılamadı.';
        await _openUrl(url.toString());
        return 'Takvim açıldı; kaydet\'e basın.';
      case ActionType.openFile:
        if (a.value.trim().isEmpty) {
          return 'Hangi dosyayı açayım? Örneğin "rapor dosyasını aç" deyin.';
        }
        final found =
            await findFiles(a.value, userFolders(Platform.environment['HOME']!));
        if (found.isEmpty) return '"${a.value}" adlı dosya bulunamadı.';
        final path = found.first.path;
        final name = found.first.uri.pathSegments.last;
        await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
        return found.length == 1
            ? '$name açıldı.'
            : '$name açıldı (${found.length} benzer dosyadan en yenisi).';
      case ActionType.setAlarm:
      case ActionType.torch:
      case ActionType.dial:
      case ActionType.sms:
      case ActionType.timer:
        return 'Bu işlem Linux üzerinde desteklenmiyor.';
    }
  }

  static List<Directory> desktopDirs() => [
        Directory('${Platform.environment['HOME']}/.local/share/applications'),
        Directory('/usr/local/share/applications'),
        Directory('/usr/share/applications'),
        Directory('/var/lib/flatpak/exports/share/applications'),
        Directory('${Platform.environment['HOME']}'
            '/.local/share/flatpak/exports/share/applications'),
        Directory('/var/lib/snapd/desktop/applications'),
      ];
}

/// .desktop dosyalarında en iyi eşleşen uygulamanın kimliği.
Future<String?> findDesktopId(String name, List<Directory> dirs) async {
  String? best;
  var score = 0.0;
  final seen = <String>{};
  for (final dir in dirs) {
    if (!await dir.exists()) continue;
    await for (final f in dir.list()) {
      if (f is! File && f is! Link) continue;
      if (!f.path.endsWith('.desktop')) continue;
      final id = f.uri.pathSegments.last.replaceFirst('.desktop', '');
      // Kullanıcının kopyası sistemdekinin yerine geçer.
      if (!seen.add(id)) continue;
      final String content;
      try {
        content = await File(f.path).readAsString(encoding: utf8);
      } catch (_) {
        continue;
      }
      // Yalnızca ana bölüm; "Yeni pencere" gibi eylem adları sayılmaz.
      final main = content
          .split(RegExp(r'^\[Desktop Action', multiLine: true))
          .first;
      if (RegExp(r'^(NoDisplay|Hidden)=true', multiLine: true)
          .hasMatch(main)) {
        continue;
      }
      Iterable<String> values(String key) => RegExp(
              '^$key(?:\\[tr\\])?=(.+)\$',
              multiLine: true)
          .allMatches(main)
          .map((m) => m[1]!.trim());
      final exec = values('Exec').firstOrNull?.split(' ').first.split('/').last;
      final s = appScore(name, values('Name'), [
        ...values('GenericName'),
        for (final k in values('Keywords')) ...k.split(';'),
        if (exec != null && exec != 'env' && exec != 'flatpak') exec,
        id.split('.').last,
      ]);
      if (s > score) {
        score = s;
        best = id;
      }
    }
  }
  return best;
}
