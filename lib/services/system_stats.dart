import 'dart:io';

/// Gerçek sistem değerleri. Okunamayan değer null kalır ve ekranda gösterilmez.
class SystemStats {
  const SystemStats({this.cpu, this.ram, this.disk, this.temperature});
  final int? cpu, ram, disk, temperature;
}

class SystemProbe {
  (int, int)? _last;

  Future<SystemStats> read() async => SystemStats(
        cpu: await _cpu(),
        ram: await _ram(),
        disk: await _disk(),
        temperature: await _temperature(),
      );

  Future<String?> _text(String path) async {
    try {
      return await File(path).readAsString();
    } catch (_) {
      return null;
    }
  }

  /// İki okuma arasındaki fark; ilk okumada değer yoktur. Android vermez.
  Future<int?> _cpu() async {
    if (!Platform.isLinux) return null;
    final line = (await _text('/proc/stat'))?.split('\n').first;
    if (line == null) return null;
    final v = line.split(RegExp(r'\s+')).skip(1).map(int.tryParse).toList();
    if (v.length < 5 || v.take(5).any((x) => x == null)) return null;
    final total = v.take(8).fold<int>(0, (a, b) => a + (b ?? 0));
    final idle = v[3]! + v[4]!;
    final last = _last;
    _last = (total, idle);
    if (last == null || total <= last.$1) return null;
    return (100 * (1 - (idle - last.$2) / (total - last.$1))).round().clamp(0, 100);
  }

  Future<int?> _ram() async {
    final info = await _text('/proc/meminfo');
    if (info == null) return null;
    int? field(String name) => int.tryParse(
        RegExp('$name:\\s+(\\d+)').firstMatch(info)?.group(1) ?? '');
    final total = field('MemTotal'), free = field('MemAvailable');
    if (total == null || free == null || total == 0) return null;
    return (100 * (total - free) / total).round();
  }

  Future<int?> _disk() async {
    if (!Platform.isLinux) return null;
    try {
      final r = await Process.run('df', ['--output=pcent', '/']);
      return int.tryParse(
          RegExp(r'(\d+)%').firstMatch('${r.stdout}')?.group(1) ?? '');
    } catch (_) {
      return null;
    }
  }

  Future<int?> _temperature() async {
    if (!Platform.isLinux) return null;
    final raw = int.tryParse(
        (await _text('/sys/class/thermal/thermal_zone0/temp'))?.trim() ?? '');
    return raw == null ? null : raw ~/ 1000;
  }
}
