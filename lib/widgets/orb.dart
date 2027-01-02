import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../services/settings.dart';
import '../services/voice.dart';
import '../theme.dart';

/// MAMI'nin tek karakteri: parlayan küre. 3B model yok, tamamı hafif çizim.
class Orb extends StatefulWidget {
  const Orb({super.key, required this.state, required this.level});
  final AssistantState state;
  final AnimationLevel level;

  @override
  State<Orb> createState() => _OrbState();
}

class _OrbState extends State<Orb> {
  final _frame = ValueNotifier<double>(0);
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;
  double _smooth = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: () {
      _visible = false;
      _restart();
    }, onShow: () {
      _visible = true;
      _restart();
    });
    _restart();
  }

  @override
  void didUpdateWidget(Orb old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) _restart();
  }

  /// Kare hızı bilinçli olarak sınırlıdır (30 / 18 fps).
  void _restart() {
    _timer?.cancel();
    _timer = null;
    if (!_visible || widget.level == AnimationLevel.off) return;
    final ms = widget.level == AnimationLevel.full ? 33 : 55;
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) {
      final speed = switch (widget.state) {
        AssistantState.thinking => 3.2,
        AssistantState.listening => 1.4,
        AssistantState.speaking => 1.6,
        AssistantState.idle => 1.0,
      };
      _smooth += (audioLevel.value - _smooth) * 0.35;
      _frame.value += ms / 1000 * speed;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'MAMI küresi: ${stateLabel(widget.state)}',
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: OrbPainter(_frame, widget.state, () => _smooth),
          ),
        ),
      );
}

String stateLabel(AssistantState s) => switch (s) {
      AssistantState.idle => 'Hazırım',
      AssistantState.listening => 'Dinliyorum…',
      AssistantState.thinking => 'Düşünüyorum…',
      AssistantState.speaking => 'Konuşuyorum…',
    };

class OrbPainter extends CustomPainter {
  OrbPainter(this.time, this.state, this.level) : super(repaint: time);
  final ValueNotifier<double> time;
  final AssistantState state;
  final double Function() level;

  static final List<(double, double, double)> _points = () {
    const n = 44;
    final golden = pi * (3 - sqrt(5));
    return [
      for (var i = 0; i < n; i++)
        () {
          final y = 1 - (i + 0.5) * 2 / n;
          final r = sqrt(1 - y * y);
          return (cos(golden * i) * r, y, sin(golden * i) * r);
        }()
    ];
  }();

  static final List<(int, int)> _edges = () {
    final out = <(int, int)>[];
    for (var i = 0; i < _points.length; i++) {
      for (var j = i + 1; j < _points.length; j++) {
        final a = _points[i], b = _points[j];
        final dx = a.$1 - b.$1, dy = a.$2 - b.$2, dz = a.$3 - b.$3;
        if (dx * dx + dy * dy + dz * dz < 0.42) out.add((i, j));
      }
    }
    return out;
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final audio = level();
    final pulse = switch (state) {
      AssistantState.idle => sin(t * 1.6) * 0.012,
      AssistantState.listening => audio * 0.10 + sin(t * 4) * 0.008,
      AssistantState.thinking => sin(t * 2.2) * 0.02,
      AssistantState.speaking =>
        audio * 0.06 + (sin(t * 7) * sin(t * 3.1)).abs() * 0.045,
    };
    // Kürenin altında platform için yer bırakılır.
    final base = min(size.width / 2.45, size.height / 2.85);
    if (base <= 4) return;
    final r = base * (1 + pulse);
    final c = Offset(size.width / 2, min(size.height / 2, base * 1.3));
    final fill = Paint();
    final line = Paint()..style = PaintingStyle.stroke;

    // Işık sütunu ve platform halkaları.
    final floor = Offset(c.dx, c.dy + base * 1.33);
    final beam = Rect.fromLTRB(
        c.dx - base * 0.07, c.dy + base * 0.9, c.dx + base * 0.07, floor.dy);
    canvas.drawRect(
        beam,
        fill
          ..shader = LinearGradient(colors: [
            MamiColors.cyan.withValues(alpha: 0),
            MamiColors.cyan.withValues(alpha: 0.7),
            MamiColors.cyan.withValues(alpha: 0),
          ]).createShader(beam));
    fill.shader = null;
    for (var i = 0; i < 4; i++) {
      final w = base * (0.5 + i * 0.42);
      final wave = state == AssistantState.listening
          ? audio * 6 * sin(t * 6 - i)
          : 0.0;
      canvas.drawOval(
          Rect.fromCenter(center: floor, width: w + wave, height: w * 0.17),
          line
            ..strokeWidth = i == 0 ? 2.4 : 1.2
            ..color = MamiColors.cyan.withValues(alpha: 0.75 - i * 0.17));
    }

    // Dış parıltı (bulanıklaştırma yerine degrade: eski donanımda ucuz).
    final halo = Rect.fromCircle(center: c, radius: r * 1.28);
    canvas.drawCircle(
        c,
        r * 1.28,
        fill
          ..shader = RadialGradient(colors: [
            MamiColors.blue.withValues(alpha: 0),
            MamiColors.blue.withValues(alpha: 0.38 + audio * 0.3),
            MamiColors.blue.withValues(alpha: 0),
          ], stops: const [0.6, 0.78, 1]).createShader(halo));

    final body = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
        c,
        r,
        fill
          ..shader = RadialGradient(colors: [
            MamiColors.tint(const Color(0xCC1B6FE0)),
            MamiColors.tint(const Color(0x991244A8)),
            MamiColors.tint(const Color(0xB31769D6)),
            MamiColors.tint(const Color(0xF03FD9F5)),
          ], stops: [0, 0.6, 0.86, 1]).createShader(body));
    fill.shader = null;
    canvas.drawCircle(
        c,
        r,
        line
          ..strokeWidth = 2
          ..color = MamiColors.tint(const Color(0xFF9FF1FF)));

    // Dönen ağ: noktalar küre üzerinde 3B döndürülüp izdüşürülür.
    final ry = t * 0.35, ca = cos(ry), sa = sin(ry);
    const tilt = 0.35;
    final ct = cos(tilt), st = sin(tilt);
    final projected = [
      for (final p in _points)
        () {
          final x = p.$1 * ca + p.$3 * sa;
          final z = -p.$1 * sa + p.$3 * ca;
          final y = p.$2 * ct - z * st;
          return (
            Offset(c.dx + x * r * 0.93, c.dy + y * r * 0.93),
            p.$2 * st + z * ct
          );
        }()
    ];
    line.strokeWidth = 0.8;
    for (final (i, j) in _edges) {
      final depth = (projected[i].$2 + projected[j].$2) / 2;
      line.color = MamiColors.tint(const Color(0xFF7FE3FF))
          .withValues(alpha: 0.10 + (depth + 1) * 0.17);
      canvas.drawLine(projected[i].$1, projected[j].$1, line);
    }
    for (var i = 0; i < projected.length; i++) {
      final (pos, depth) = projected[i];
      fill.color = Colors.white.withValues(alpha: 0.25 + (depth + 1) * 0.35);
      canvas.drawCircle(pos, (i % 9 == 0 ? 2.8 : 1.4) * (1 + depth * 0.3), fill);
    }

    // Yörüngeler.
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(i * pi / 3 + sin(t * 0.2 + i) * 0.15);
      final orbit = Rect.fromCenter(
          center: Offset.zero, width: r * 2.32, height: r * 0.78);
      line
        ..strokeWidth = 1.1
        ..color = MamiColors.tint(const Color(0xFF8BE9FF)).withValues(alpha: 0.5);
      canvas.drawOval(orbit, line);
      final a = t * (0.9 + i * 0.25) + i * 2;
      fill.color = Colors.white;
      canvas.drawCircle(
          Offset(cos(a) * orbit.width / 2, sin(a) * orbit.height / 2), 2.4, fill);
      canvas.restore();
    }

    // Parlak çekirdek.
    final core = r * (0.2 + audio * 0.08);
    canvas.drawCircle(
        c,
        core,
        fill
          ..shader = RadialGradient(colors: [
            Colors.white,
            MamiColors.tint(const Color(0xE65CEBFF)),
            MamiColors.tint(const Color(0x0022D3EE)),
          ], stops: [0.15, 0.4, 1])
              .createShader(Rect.fromCircle(center: c, radius: core)));
    fill.shader = null;

    // Düşünürken dönen yaylar, dinlerken yayılan dalga.
    if (state == AssistantState.thinking) {
      line
        ..strokeWidth = 3
        ..color = MamiColors.cyan;
      for (var i = 0; i < 3; i++) {
        canvas.drawArc(Rect.fromCircle(center: c, radius: r * 1.12),
            t * 2 + i * 2 * pi / 3, 0.8, false, line);
      }
    } else if (state == AssistantState.listening) {
      for (var i = 0; i < 2; i++) {
        final phase = (t * 0.7 + i * 0.5) % 1;
        canvas.drawCircle(
            c,
            r * (1.03 + phase * 0.22),
            line
              ..strokeWidth = 1.6
              ..color = MamiColors.cyan.withValues(alpha: (1 - phase) * 0.7));
      }
    }
  }

  @override
  bool shouldRepaint(OrbPainter old) => old.state != state;
}

/// Durum hapındaki küçük ses dalgası.
class Waveform extends StatelessWidget {
  const Waveform({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: audioLevel,
        builder: (_, v, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 9; i++)
            Container(
              width: 2.5,
              height: 4 + 14 * v * (1 - (i - 4).abs() / 6),
              margin: const EdgeInsets.symmetric(horizontal: 1),
              color: MamiColors.cyan,
            ),
        ]),
      );
}
