import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Yıldızlı gökyüzü ve dağ silüeti. Sabittir; bir kez çizilip önbelleklenir.
class StarBackground extends StatelessWidget {
  const StarBackground({super.key, required this.child, this.mountains = true});
  final Widget child;
  final bool mountains;

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
            child: RepaintBoundary(
                child: CustomPaint(painter: _SkyPainter(mountains)))),
        child,
      ]);
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.mountains);
  final bool mountains;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [MamiColors.background, Color(0xFF0A1A38), Color(0xFF050B1A)],
            stops: [0, 0.62, 1],
          ).createShader(rect));

    final random = Random(7);
    final star = Paint();
    for (var i = 0; i < 110; i++) {
      final p = Offset(random.nextDouble() * size.width,
          random.nextDouble() * size.height * 0.75);
      final big = i % 17 == 0;
      star.color = const Color(0xFF9BD8FF)
          .withValues(alpha: 0.25 + random.nextDouble() * 0.6);
      canvas.drawCircle(p, big ? 1.8 : 0.8, star);
    }

    if (!mountains) return;
    void ridge(double base, double amp, Color color, int seed) {
      final r = Random(seed);
      final path = Path()..moveTo(0, size.height);
      var x = 0.0;
      path.lineTo(0, size.height * base);
      while (x < size.width) {
        x += 30 + r.nextDouble() * 50;
        path.lineTo(x, size.height * (base - r.nextDouble() * amp));
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    ridge(0.66, 0.09, const Color(0xFF0C1C3C), 3);
    ridge(0.70, 0.06, const Color(0xFF07122A), 11);
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.mountains != mountains;
}
