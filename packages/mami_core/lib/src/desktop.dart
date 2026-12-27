/// Masaüstü yardımcıları: ekran listesi ve canlı kamera karelerini ayırma.
library;

import 'dart:convert';
import 'dart:typed_data';

class Monitor {
  const Monitor(this.name, this.x, this.y, this.width, this.height);
  final String name;
  final int x, y, width, height;

  String get label => '$name (${width}x$height)';

  /// grim/maim için "X,Y GxY" bölgesi.
  String get grimRegion => '$x,$y ${width}x$height';
  String get maimRegion => '${width}x$height+$x+$y';
}

/// `xrandr --listmonitors` çıktısı.
List<Monitor> parseXrandr(String output) => [
      for (final m in RegExp(
              r'^\s*\d+:\s+\S+\s+(\d+)/\d+x(\d+)/\d+\+(\d+)\+(\d+)\s+(\S+)',
              multiLine: true)
          .allMatches(output))
        Monitor(m[5]!, int.parse(m[3]!), int.parse(m[4]!), int.parse(m[1]!),
            int.parse(m[2]!))
    ];

/// `hyprctl monitors -j` veya `swaymsg -t get_outputs` JSON çıktısı.
List<Monitor> parseWaylandMonitors(String output) {
  try {
    return [
      for (final m in (jsonDecode(output) as List).cast<Map>())
        if (m['active'] != false && m['name'] is String)
          () {
            final rect = m['rect'] as Map? ?? m;
            // Hyprland fiziksel boyut verir; bölge mantıksal boyut ister.
            final scale = (m['scale'] as num?)?.toDouble() ?? 1;
            final divide = m['rect'] == null && scale > 0 ? scale : 1.0;
            return Monitor(
                m['name'] as String,
                (rect['x'] as num).toInt(),
                (rect['y'] as num).toInt(),
                ((rect['width'] as num) / divide).round(),
                ((rect['height'] as num) / divide).round());
          }()
    ];
  } catch (_) {
    return const [];
  }
}

/// ffmpeg'in art arda yazdığı MJPEG akışını tek tek JPEG karelerine böler.
class JpegSplitter {
  final _buffer = BytesBuilder(copy: false);
  static const _limit = 8 * 1024 * 1024;

  /// Yeni veriyle tamamlanan kareleri döndürür.
  List<Uint8List> add(List<int> chunk) {
    _buffer.add(chunk);
    final data = _buffer.takeBytes();
    final frames = <Uint8List>[];
    var start = -1;
    var consumed = 0;
    for (var i = 0; i + 1 < data.length; i++) {
      if (data[i] != 0xff) continue;
      if (start < 0 && data[i + 1] == 0xd8) {
        start = i;
        i++;
      } else if (start >= 0 && data[i + 1] == 0xd9) {
        frames.add(Uint8List.fromList(data.sublist(start, i + 2)));
        consumed = i + 2;
        start = -1;
        i++;
      }
    }
    var keep = start >= 0 ? start : consumed;
    // Başlangıç işaretinin ilk baytı parçanın sonunda kalmış olabilir.
    if (start < 0 && data.length > consumed && data.last == 0xff) {
      keep = data.length - 1;
    } else if (start < 0) {
      keep = data.length;
    }
    if (data.length - keep < _limit) _buffer.add(data.sublist(keep));
    return frames;
  }
}
