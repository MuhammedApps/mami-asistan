import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

/// Kürenin yanındaki portre. Görsel 3×2'lik bir kare takımıysa (üstte gözler
/// açık, altta kapalı/konuşan) duruma göre canlanır; tek fotoğrafsa durur.
class Portrait extends StatefulWidget {
  const Portrait({super.key, required this.load, required this.state});
  final Future<List<int>> Function() load;
  final AssistantState state;

  @override
  State<Portrait> createState() => _PortraitState();
}

class _PortraitState extends State<Portrait> {
  ui.Image? _image;
  Timer? _timer;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _read();
    _timer = Timer.periodic(const Duration(milliseconds: 180), (_) {
      if (mounted && _sheet) setState(() => _tick++);
    });
  }

  Future<void> _read() async {
    try {
      final codec = await ui.instantiateImageCodec(
          Uint8List.fromList(await widget.load()));
      final frame = await codec.getNextFrame();
      if (mounted) setState(() => _image = frame.image);
    } catch (_) {}
  }

  bool get _sheet {
    final i = _image;
    if (i == null) return false;
    final ratio = i.width / i.height;
    return ratio > 1.15 && ratio < 1.32;
  }

  /// (sütun, satır)
  (int, int) get _cell => switch (widget.state) {
        AssistantState.speaking => _tick.isEven ? (1, 0) : (1, 1),
        AssistantState.thinking => (2, 1),
        AssistantState.listening => (0, 0),
        // Ara sıra göz kırpar.
        AssistantState.idle => _tick % 22 == 0 ? (0, 1) : (0, 0),
      };

  @override
  void dispose() {
    _timer?.cancel();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return AspectRatio(
      aspectRatio: 0.82,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: CustomPaint(
            painter: _Painter(image, _sheet ? _cell : null)),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.image, this.cell);
  final ui.Image image;
  final (int, int)? cell;

  @override
  void paint(Canvas canvas, Size size) {
    var source = Rect.fromLTWH(
        0, 0, image.width.toDouble(), image.height.toDouble());
    final c = cell;
    if (c != null) {
      final w = image.width / 3, h = image.height / 2;
      source = Rect.fromLTWH(c.$1 * w, c.$2 * h, w, h);
    }
    // Alanı dolduracak şekilde ortadan kırpılır.
    final fitted = applyBoxFit(BoxFit.cover, source.size, size);
    canvas.drawImageRect(
        image,
        Alignment.center.inscribe(fitted.source, source),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_Painter old) => old.cell != cell || old.image != image;
}
