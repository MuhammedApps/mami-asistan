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

  /// Tasarımdaki robot yüzlü enerji küresi. Bulanıklaştırma yok; eski
  /// donanımda ucuz kalır.
  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final audio = level();
    final pulse = switch (state) {
      AssistantState.idle => sin(t * 1.6) * 0.012,
      AssistantState.listening => audio * 0.08 + sin(t * 4) * 0.008,
      AssistantState.thinking => sin(t * 2.2) * 0.02,
      AssistantState.speaking =>
        audio * 0.05 + (sin(t * 7) * sin(t * 3.1)).abs() * 0.035,
    };
    final base = min(size.width, size.height) / 2.4;
    if (base <= 4) return;
    final r = base * (1 + pulse);
    final c = size.center(Offset.zero);
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final halo = Rect.fromCircle(center: c, radius: r * 1.2);
    canvas.drawCircle(
        c,
        r * 1.2,
        fill
          ..shader = RadialGradient(colors: [
            MamiColors.blue.withValues(alpha: 0),
            MamiColors.blue.withValues(alpha: 0.30 + audio * 0.3),
            MamiColors.blue.withValues(alpha: 0),
          ], stops: const [0.6, 0.8, 1]).createShader(halo));
    fill.shader = null;

    // Dönen halkalar.
    for (var i = 0; i < 3; i++) {
      final radius = r * (1.14 - i * 0.09);
      final turn = t * (i.isEven ? 0.6 : -0.45) + i * 2;
      line
        ..strokeWidth = i == 1 ? 3 : 1.4
        ..color = MamiColors.cyan.withValues(alpha: 0.75 - i * 0.12);
      for (var k = 0; k < 2; k++) {
        canvas.drawArc(Rect.fromCircle(center: c, radius: radius),
            turn + k * pi, 1.5 + i * 0.3, false, line);
      }
    }

    // Baş.
    final head = Rect.fromCircle(center: c, radius: r * 0.82);
    canvas.drawCircle(
        c,
        r * 0.82,
        fill
          ..shader = RadialGradient(center: const Alignment(0, -0.4), colors: [
            MamiColors.tint(const Color(0xFF2A4A86)),
            MamiColors.tint(const Color(0xFF0B1530)),
          ]).createShader(head));
    fill.shader = null;
    canvas.drawCircle(
        c,
        r * 0.82,
        line
          ..strokeWidth = 2.5
          ..color = MamiColors.cyan);

    // Yüz siperi ve gözler.
    final visor = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: r * 1.18, height: r * 0.72),
        Radius.circular(r * 0.34));
    canvas.drawRRect(visor, fill..color = const Color(0xFF040812));
    canvas.drawRRect(
        visor,
        line
          ..strokeWidth = 1.5
          ..color = MamiColors.cyan.withValues(alpha: 0.6));
    final blink = (t % 4.5) > 4.35 ? 0.15 : 1.0;
    final open = blink *
        switch (state) {
          AssistantState.listening => 1.15 + audio * 0.3,
          AssistantState.thinking => 0.45,
          _ => 1.0,
        };
    final look = state == AssistantState.thinking ? sin(t * 2) * r * 0.08 : 0.0;
    for (final side in const [-1, 1]) {
      final eye = Rect.fromCenter(
          center: c.translate(side * r * 0.24 + look, -r * 0.03),
          width: r * 0.15,
          height: r * 0.28 * open);
      canvas.drawOval(
          eye.inflate(r * 0.045),
          fill..color = MamiColors.cyan.withValues(alpha: 0.35));
      canvas.drawOval(
          eye, fill..color = MamiColors.tint(const Color(0xFF9FF1FF)));
    }
    // Konuşurken ağız çizgisi ses ile oynar.
    if (state == AssistantState.speaking) {
      final h = r * (0.02 + audio * 0.08);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(
                  center: c.translate(0, r * 0.22),
                  width: r * 0.22,
                  height: h),
              Radius.circular(h)),
          fill..color = MamiColors.cyan);
    } else if (state == AssistantState.listening) {
      final phase = (t * 0.8) % 1;
      canvas.drawCircle(
          c,
          r * (0.9 + phase * 0.3),
          line
            ..strokeWidth = 1.6
            ..color = MamiColors.cyan.withValues(alpha: (1 - phase) * 0.7));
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
