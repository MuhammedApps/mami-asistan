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

  @override
  Future<String> run(DeviceAction a) async {
    switch (a.type) {
      case ActionType.openUrl:
        return _openUrl(a.value);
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
      case ActionType.setAlarm:
      case ActionType.torch:
        return 'Bu işlem Linux üzerinde desteklenmiyor.';
    }
  }

  static List<Directory> desktopDirs() => [
        Directory('${Platform.environment['HOME']}/.local/share/applications'),
        Directory('/usr/local/share/applications'),
        Directory('/usr/share/applications'),
        Directory('/var/lib/flatpak/exports/share/applications'),
      ];
}

/// .desktop dosyalarında ada göre arar: önce tam, sonra önek eşleşmesi.
Future<String?> findDesktopId(String name, List<Directory> dirs) async {
  final wanted = trLower(name.trim());
  if (wanted.isEmpty) return null;
  String? prefix;
  for (final dir in dirs) {
    if (!await dir.exists()) continue;
    await for (final f in dir.list()) {
      if (f is! File && f is! Link) continue;
      if (!f.path.endsWith('.desktop')) continue;
      final String content;
      try {
        content = await File(f.path).readAsString(encoding: utf8);
      } catch (_) {
        continue;
      }
      // Yalnızca ana bölüm; "Yeni pencere" gibi eylem adları sayılmaz.
      final main = content.split(RegExp(r'^\[Desktop Action', multiLine: true)).first;
      if (RegExp(r'^NoDisplay=true', multiLine: true).hasMatch(main)) continue;
      final id = f.uri.pathSegments.last.replaceFirst('.desktop', '');
      for (final m in RegExp(r'^Name(\[tr\])?=(.+)$', multiLine: true)
          .allMatches(main)) {
        final n = trLower(m[2]!.trim());
        if (n == wanted) return id;
        if (n.startsWith(wanted)) prefix ??= id;
      }
    }
  }
  return prefix;
}
