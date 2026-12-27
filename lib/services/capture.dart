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
  CaptureService(this.directory);
  final Directory directory;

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

  Future<Attachment> _import(String path, String name) async {
    if (mimeForName(name) == null) {
      throw CaptureException('Bu dosya türü desteklenmiyor: $name');
    }
    if (await File(path).length() > maxAttachmentBytes) {
      throw CaptureException('Dosya 14 MB sınırını aşıyor.');
    }
    return _attachment(await File(path).copy(await _target(name)));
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
    return _attachment(File(path));
  }

  Future<Attachment?> pickFile({List<String>? extensions}) async {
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
    return _import(file.path, file.name);
  }

  Future<Attachment?> takePhoto() async {
    cameraActive.value = true;
    try {
      if (Platform.isAndroid) {
        final shot = await ImagePicker().pickImage(
            source: ImageSource.camera, maxWidth: 2048, imageQuality: 85);
        return shot == null ? null : await _import(shot.path, 'foto.jpg');
      }
      final path = await _target('foto.jpg');
      // İlk kareler karanlık olabildiği için 15. kare alınır.
      final result = await Process.run('ffmpeg', [
        '-hide_banner', '-loglevel', 'error', '-f', 'v4l2', //
        '-i', '/dev/video0', '-vf', r'select=gte(n\,15)', '-frames:v', '1', path
      ]).timeout(const Duration(seconds: 20));
      if (result.exitCode != 0) {
        throw CaptureException('Kameraya erişilemedi (/dev/video0).');
      }
      return _attachment(File(path));
    } on ProcessException {
      throw CaptureException('Kamera için "ffmpeg" paketini kurun.');
    } finally {
      cameraActive.value = false;
    }
  }

  /// Android'de galeriden ekran görüntüsü seçilir; Linux'ta doğrudan alınır.
  Future<Attachment?> screenshot(
      {Duration delay = const Duration(seconds: 3)}) async {
    if (Platform.isAndroid) {
      final shot = await ImagePicker().pickImage(source: ImageSource.gallery);
      return shot == null ? null : await _import(shot.path, shot.name);
    }
    await Future<void>.delayed(delay);
    final path = await _target('ekran.png');
    final tools = <List<String>>[
      ['grim', path],
      ['spectacle', '-b', '-n', '-o', path],
      ['gnome-screenshot', '-f', path],
      ['maim', path],
      ['scrot', path],
    ];
    for (final tool in tools) {
      try {
        final r = await Process.run(tool.first, tool.sublist(1))
            .timeout(const Duration(seconds: 15));
        if (r.exitCode == 0 && await File(path).exists()) {
          return _attachment(File(path));
        }
      } catch (_) {}
    }
    throw CaptureException('Ekran görüntüsü alınamadı. grim, spectacle, '
        'gnome-screenshot, maim veya scrot kurun.');
  }

  Future<void> delete(Attachment a) async {
    final f = File(a.path);
    if (await f.exists()) await f.delete();
  }
}
