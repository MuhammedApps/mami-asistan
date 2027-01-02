import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mami_core/mami_core.dart';

/// Kamera şu anda kullanılıyorsa true (arayüzde gösterilir).
final cameraActive = ValueNotifier<bool>(false);

class CaptureException implements Exception {
  CaptureException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Dosya, fotoğraf ve ekran görüntüsü alma. Alınan dosyalar uygulamanın
/// kendi klasörüne kopyalanır.
class CaptureService {
  CaptureService(this.directory, {this.monitorSource, this.vault});
  final Directory directory;

  /// Doluysa saklanan dosyalar şifrelenir.
  final Vault? vault;

  Future<List<int>> read(String path) =>
      vault?.readFile(path) ?? File(path).readAsBytes();

  Future<Attachment> _stored(File f) async {
    await vault?.protectFile(f);
    return _attachment(f);
  }

  Future<void> protectAll() async {
    for (final a in list()) {
      try {
        await vault?.protectFile(File(a.path));
      } catch (_) {}
    }
  }

  /// Testlerde sistem araçları yerine kullanılır.
  final Future<List<Monitor>> Function()? monitorSource;

  List<Attachment> list() {
    if (!directory.existsSync()) return const [];
    final files = directory.listSync().whereType<File>().toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return [
      for (final f in files)
        if (mimeForName(f.path) != null) _attachment(f)
    ];
  }

  Attachment _attachment(File f) => Attachment(
      name: f.uri.pathSegments.last.replaceFirst(RegExp(r'^\d+_'), ''),
      mime: mimeForName(f.path)!,
      path: f.path);

  Future<String> _target(String name) async {
    await directory.create(recursive: true);
    final safe = name.replaceAll(RegExp(r'[/\\]'), '_');
    return '${directory.path}/${DateTime.now().millisecondsSinceEpoch}_$safe';
  }

  Future<Attachment> _import(String path, String name,
      [int maxBytes = maxAttachmentBytes]) async {
    if (mimeForName(name) == null) {
      throw CaptureException('Bu dosya türü desteklenmiyor: $name');
    }
    if (await File(path).length() > maxBytes) {
      throw CaptureException(
          'Dosya ${maxBytes ~/ (1024 * 1024)} MB sınırını aşıyor.');
    }
    return _stored(await File(path).copy(await _target(name)));
  }

  /// Eşleşmiş cihazdan gelen dosyayı kaydeder.
  Future<Attachment> saveBytes(String name, List<int> bytes) async {
    if (mimeForName(name) == null) {
      throw CaptureException('Bu dosya türü desteklenmiyor: $name');
    }
    if (bytes.length > maxAttachmentBytes) {
      throw CaptureException('Dosya 14 MB sınırını aşıyor.');
    }
    final path = await _target(name);
    await File(path).writeAsBytes(bytes, flush: true);
    return _stored(File(path));
  }

  Future<Attachment?> pickFile(
      {List<String>? extensions, int maxBytes = maxAttachmentBytes}) async {
    final file = await openFile(acceptedTypeGroups: [
      XTypeGroup(
        label: 'Belge ve görseller',
        extensions: extensions ?? supportedExtensions,
        // Android uzantıya değil MIME türüne göre süzer.
        mimeTypes: {
          for (final e in extensions ?? supportedExtensions)
            mimeForName('x.$e')!
        }.toList(),
      )
    ]);
    if (file == null) return null;
    return _import(file.path, file.name, maxBytes);
  }

  /// Ekran listesi (Hyprland, Sway, X11/XWayland). Bulunamazsa boş.
  Future<List<Monitor>> monitors() async {
    final source = monitorSource;
    if (source != null) return source();
    Future<String> run(String tool, List<String> args) async {
      try {
        final r = await Process.run(tool, args)
            .timeout(const Duration(seconds: 5));
        return r.exitCode == 0 ? '${r.stdout}' : '';
      } catch (_) {
        return '';
      }
    }

    for (final list in [
      parseWaylandMonitors(await run('hyprctl', ['monitors', '-j'])),
      parseWaylandMonitors(
          await run('swaymsg', ['-t', 'get_outputs', '-r'])),
      parseXrandr(await run('xrandr', ['--listmonitors'])),
    ]) {
      if (list.isNotEmpty) return list;
    }
    return const [];
  }

  static Future<bool> _try(String tool, List<String> args, String path,
      {Duration timeout = const Duration(seconds: 15)}) async {
    try {
      final r = await Process.run(tool, args).timeout(timeout);
      return r.exitCode == 0 && await File(path).exists();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _fullScreen(String path) async =>
      await _try('grim', [path], path) ||
      await _try('spectacle', ['-b', '-n', '-f', '-o', path], path) ||
      await _try('gnome-screenshot', ['-f', path], path) ||
      await _try('maim', [path], path) ||
      await _try('scrot', [path], path);

  Future<bool> _region(String path) async {
    const wait = Duration(minutes: 1);
    try {
      final area = await Process.run('slurp', const []).timeout(wait);
      if (area.exitCode == 0 &&
          await _try('grim', ['-g', '${area.stdout}'.trim(), path], path)) {
        return true;
      }
    } catch (_) {}
    return await _try('spectacle', ['-b', '-n', '-r', '-o', path], path,
            timeout: wait) ||
        await _try('maim', ['-s', path], path, timeout: wait) ||
        await _try('gnome-screenshot', ['-a', '-f', path], path, timeout: wait);
  }

  Future<bool> _monitor(Monitor m, String path) async {
    if (await _try('grim', ['-o', m.name, path], path) ||
        await _try('maim', ['-g', m.maimRegion, path], path)) {
      return true;
    }
    // Tek ekran seçemeyen araçlar: tümünü al, ffmpeg ile kırp.
    final all = '$path.tum.png';
    if (!await _fullScreen(all)) return false;
    final ok = await _try(
        'ffmpeg',
        [
          '-hide_banner', '-loglevel', 'error', '-y', '-i', all, //
          '-vf', 'crop=${m.width}:${m.height}:${m.x}:${m.y}', path
        ],
        path);
    await File(all).delete();
    return ok;
  }

  /// Android'de galeriden ekran görüntüsü seçilir; Linux'ta [target]
  /// ('all', 'region' veya ekran adı) alınır.
  Future<Attachment?> screenshot(
      {String target = 'all',
      Duration delay = const Duration(seconds: 3)}) async {
    if (Platform.isAndroid) {
      final shot = await ImagePicker().pickImage(source: ImageSource.gallery);
      return shot == null ? null : await _import(shot.path, shot.name);
    }
    final chosen =
        (await monitors()).where((m) => m.name == target).firstOrNull;
    if (target != 'all' && target != 'region' && chosen == null) {
      throw CaptureException('"$target" ekranı artık bağlı değil.');
    }
    await Future<void>.delayed(delay);
    final path = await _target('ekran.png');
    final ok = chosen != null
        ? await _monitor(chosen, path)
        : target == 'region'
            ? await _region(path)
            : await _fullScreen(path);
    if (ok) return _stored(File(path));
    throw CaptureException('Ekran görüntüsü alınamadı. Wayland: grim ve slurp '
        '(veya spectacle); X11: maim kurun.');
  }

  Future<void> delete(Attachment a) async {
    final f = File(a.path);
    if (await f.exists()) await f.delete();
  }
}
