import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../services/capture.dart';
import '../theme.dart';

/// Röntgen yardımcısı, uygulamanın yanındaki "xray" klasöründedir.
String xrayPath() =>
    '${File(Platform.resolvedExecutable).parent.path}/xray/xray';

/// Bilgisayarda ekranın yalnız küçük bir karesini kaplayan kamera penceresi.
/// Normal görüntü ile "röntgen efekti" arasında geçiş yapılır.
class CameraPanel extends StatefulWidget {
  const CameraPanel(this.captures,
      {super.key, required this.onPhoto, required this.onClose});
  final CaptureService captures;
  final ValueChanged<Attachment> onPhoto;
  final VoidCallback onClose;

  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> {
  final _xrayAvailable = File(xrayPath()).existsSync();
  final _frame = ValueNotifier<Uint8List?>(null);
  Process? _process;
  int _run = 0;
  bool _xray = false;
  bool _twoBoxes = false;
  double _size = 0.55;
  String? _error;
  Offset? _position; // null: sağ alt köşe

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
    unawaited(_start());
  }

  /// Önce eski süreci kapatır (kamerayı bıraksın), sonra seçili kipi açar.
  Future<void> _start() async {
    final run = ++_run;
    final old = _process;
    _process = null;
    _frame.value = null;
    setState(() => _error = null);
    if (old != null) {
      old.kill();
      await old.exitCode.timeout(const Duration(seconds: 3), onTimeout: () {
        old.kill(ProcessSignal.sigkill);
        return -1;
      });
    }
    if (!mounted || run != _run) return;
    final xray = _xray;
    try {
      final process = xray
          ? await Process.start(xrayPath(), const [])
          : await Process.start('ffmpeg', [
              '-hide_banner', '-loglevel', 'error', '-f', 'v4l2', //
              '-i', '/dev/video0', '-vf',
              "crop='min(iw,ih)':'min(iw,ih)',scale=640:640,fps=12",
              '-q:v', '5', '-f', 'mjpeg', 'pipe:1'
            ]);
      if (!mounted || run != _run) {
        process.kill();
        return;
      }
      _process = process;
      unawaited(process.stderr.drain<void>());
      unawaited(process.stdin.done.then<void>((_) {}, onError: (_) {}));
      final splitter = JpegSplitter();
      process.stdout.listen((chunk) {
        final frames = splitter.add(chunk);
        if (frames.isNotEmpty && mounted && run == _run) {
          _frame.value = frames.last;
        }
      });
      if (xray) {
        _send('count ${_twoBoxes ? 2 : 1}');
        if (!_twoBoxes) _send('size $_size');
      }
      unawaited(process.exitCode.then((_) {
        if (!mounted || run != _run) return;
        _frame.value = null;
        setState(() => _error = xray
            ? 'Röntgen efekti açılamadı. Kamerayı başka bir uygulama '
                'kullanıyor olabilir.'
            : 'Kameraya erişilemedi (/dev/video0).');
      }));
    } on ProcessException {
      if (mounted && run == _run) {
        setState(() => _error = xray
            ? 'Röntgen bileşeni çalıştırılamadı.'
            : 'Kamera için "ffmpeg" paketini kurun.');
      }
    }
  }

  void _send(String command) {
    if (_xray) _process?.stdin.writeln(command);
  }

  Future<void> _take() async {
    final bytes = _frame.value;
    if (bytes == null) return;
    try {
      final file = await widget.captures.saveBytes('foto.jpg', bytes);
      widget.onPhoto(file);
    } catch (e) {
      if (mounted) setState(() => _error = 'Fotoğraf alınamadı: $e');
    }
  }

  @override
  void dispose() {
    _run++;
    _process?.kill();
    _frame.dispose();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        // Pencerenin küçük bir bölümü: kısa kenarın yarısını geçmez.
        final side = (box.biggest.shortestSide * 0.46).clamp(260.0, 420.0);
        final height = side + (_xray ? 180 : 110);
        final maxX = (box.maxWidth - side - 8).clamp(8.0, double.infinity);
        final maxY = (box.maxHeight - height - 8).clamp(8.0, double.infinity);
        final wanted = _position ?? Offset(maxX - 8, maxY - 60);
        final at = Offset(
            wanted.dx.clamp(8.0, maxX), wanted.dy.clamp(8.0, maxY));
        return Stack(children: [
          Positioned(
            left: at.dx,
            top: at.dy,
            width: side,
            child: _window(side, at),
          ),
        ]);
      });

  Widget _window(double side, Offset at) => Material(
        elevation: 12,
        color: MamiColors.background,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: MamiColors.border)),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) =>
                setState(() => _position = (_position ?? at) + d.delta),
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: SizedBox(
                height: 40,
                child: Row(children: [
                  const SizedBox(width: 12),
                  const Text('Kamera',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                      tooltip: 'Kamerayı kapat',
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.close, size: 18)),
                ]),
              ),
            ),
          ),
          SizedBox(width: side, height: side, child: _view(side)),
          if (_xrayAvailable)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Normal')),
                  ButtonSegment(value: true, label: Text('Röntgen')),
                ],
                selected: {_xray},
                onSelectionChanged: (s) {
                  _xray = s.first;
                  unawaited(_start());
                },
              ),
            ),
          if (_xray) _boxControls(),
          Padding(
            padding: const EdgeInsets.all(8),
            child: ValueListenableBuilder<Uint8List?>(
              valueListenable: _frame,
              builder: (_, frame, _) => FilledButton.icon(
                  onPressed: frame == null ? null : _take,
                  icon: const Icon(Icons.camera_alt, size: 18),
                  label: const Text('Çek')),
            ),
          ),
        ]),
      );

  Widget _view(double side) => ColoredBox(
        color: Colors.black,
        child: _error != null
            ? Center(
                child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white)),
              ))
            : GestureDetector(
                // Röntgen kipinde fareyle sürükleyerek kutu taşınır.
                onPanUpdate: (d) => _send(
                    'move ${d.localPosition.dx / side} '
                    '${d.localPosition.dy / side}'),
                onTapDown: (d) => _send('move ${d.localPosition.dx / side} '
                    '${d.localPosition.dy / side}'),
                child: ValueListenableBuilder<Uint8List?>(
                  valueListenable: _frame,
                  builder: (_, frame, _) => frame == null
                      ? Center(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                              const CircularProgressIndicator(),
                              if (_xray) ...const [
                                SizedBox(height: 10),
                                Text('Röntgen efekti hazırlanıyor…',
                                    style: TextStyle(color: Colors.white)),
                              ],
                            ]))
                      // Normal görüntü yalnız ekranda aynalanır; çekilen
                      // fotoğraftaki yazılar düz kalır. Röntgen karesi
                      // yardımcıdan zaten aynalı gelir.
                      : Transform.flip(
                          flipX: !_xray,
                          child: Image.memory(frame,
                              width: side,
                              height: side,
                              fit: BoxFit.cover,
                              gaplessPlayback: true),
                        ),
                ),
              ),
      );

  Widget _boxControls() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: Slider(
                min: 0.2,
                max: 1,
                value: _size,
                label: 'Kutu boyutu',
                onChanged: (v) {
                  setState(() => _size = v);
                  _send('size $v');
                },
              ),
            ),
            IconButton(
                tooltip: _twoBoxes ? 'Tek kutu' : 'İki kutu',
                onPressed: () {
                  setState(() => _twoBoxes = !_twoBoxes);
                  _send('count ${_twoBoxes ? 2 : 1}');
                  if (!_twoBoxes) _send('size $_size');
                },
                icon: Icon(
                    _twoBoxes ? Icons.filter_1 : Icons.filter_2,
                    size: 20)),
          ]),
          Text(
              'Parmaklarınızı birleştirip kutuyu taşıyın; iki elle '
              'boyutlandırın.\nEğlence efektidir, gerçek röntgen değildir.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: MamiColors.muted)),
        ]),
      );
}
