import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../services/capture.dart';
import '../theme.dart';
import 'library_view.dart';

enum CameraMode {
  normal('Normal', null),
  xray('Röntgen', 'xray'),
  effect('Efekt', 'effect'),
  book('Kitap', 'book');

  const CameraMode(this.label, this.helper);
  final String label;

  /// Yardımcı programdaki kip adı; null ise ffmpeg kullanılır.
  final String? helper;
}

/// Kamera yardımcısı, uygulamanın yanındaki "xray" klasöründedir.
String xrayPath() =>
    '${File(Platform.resolvedExecutable).parent.path}/xray/xray';

/// Bilgisayarda ekranın yalnız küçük bir karesini kaplayan kamera penceresi.
/// Normal görüntü, röntgen, el efektleri ve kitaplık arasında geçiş yapılır.
class CameraPanel extends StatefulWidget {
  const CameraPanel(this.app, {super.key});
  final AppState app;

  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> {
  final _xrayAvailable = File(xrayPath()).existsSync();
  final _frame = ValueNotifier<Uint8List?>(null);
  Process? _process;
  int _run = 0;
  CameraMode _mode = CameraMode.normal;
  bool _skeleton = false;
  final _library = GlobalKey<LibraryViewState>();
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
    final helper = _mode.helper != null;
    try {
      final process = helper
          // Türkçe dil ayarı takip kütüphanesini bozar; dil "C" verilir.
          ? await Process.start(xrayPath(), const [],
              environment: const {'LC_ALL': 'C.UTF-8'})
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
      // Yardımcının "@" ile başlayan satırları el hareketi olaylarıdır.
      var lastError = '';
      process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((line) {
        if (line.startsWith('@') && mounted && run == _run) {
          _event(line.substring(1));
        } else if (line.contains('Error') || line.contains('açılamadı')) {
          lastError = line.length > 160 ? line.substring(0, 160) : line;
        }
      });
      unawaited(process.stdin.done.then<void>((_) {}, onError: (_) {}));
      final splitter = JpegSplitter();
      process.stdout.listen((chunk) {
        final frames = splitter.add(chunk);
        if (frames.isNotEmpty && mounted && run == _run) {
          _frame.value = frames.last;
        }
      });
      if (helper) _configure();
      unawaited(process.exitCode.then((code) {
        if (!mounted || run != _run) return;
        _frame.value = null;
        // Gerçek sebep ekranda görünsün (kod 2: kamera açılamadı).
        setState(() => _error = helper
            ? code == 2
                ? 'Kamera açılamadı. Başka bir uygulama kullanıyor olabilir.'
                : 'Kamera kipi hata verdi (kod $code).\n$lastError'
            : 'Kameraya erişilemedi (/dev/video0).');
      }));
    } on ProcessException {
      if (mounted && run == _run) {
        setState(() => _error = helper
            ? 'Kamera bileşeni çalıştırılamadı.'
            : 'Kamera için "ffmpeg" paketini kurun.');
      }
    }
  }

  void _send(String command) {
    if (_mode.helper != null) _process?.stdin.writeln(command);
  }

  void _configure() {
    _send('mode ${_mode.helper}');
    _send('skeleton ${_skeleton ? 1 : 0}');
    _send('count ${_twoBoxes ? 2 : 1}');
    if (!_twoBoxes) _send('size $_size');
  }

  void _event(String event) {
    if (_mode == CameraMode.effect && event == 'mute') {
      unawaited(widget.app.stopAll());
    } else if (_mode == CameraMode.book) {
      _library.currentState?.handle(event);
    }
  }

  void _select(CameraMode mode) {
    if (mode == _mode) return;
    // Yardımcı zaten açıksa yalnız kip değişir; kamera kapanıp açılmaz.
    final running = _mode.helper != null && _process != null && _error == null;
    setState(() => _mode = mode);
    if (running && mode.helper != null) {
      _configure();
    } else {
      unawaited(_start());
    }
  }

  Future<void> _take() async {
    final bytes = _frame.value;
    if (bytes == null) return;
    try {
      final file = await widget.app.captures.saveBytes('foto.jpg', bytes);
      widget.app.attachPhoto(file);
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
        final height = side + (_mode == CameraMode.xray ? 190 : 140);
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
                      onPressed: widget.app.closeCamera,
                      icon: const Icon(Icons.close, size: 18)),
                ]),
              ),
            ),
          ),
          SizedBox(width: side, height: side, child: _view(side)),
          if (_xrayAvailable)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 4, children: [
                for (final mode in CameraMode.values)
                  ChoiceChip(
                    label: Text(mode.label,
                        style: const TextStyle(fontSize: 11)),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    selected: _mode == mode,
                    onSelected: (_) => _select(mode),
                  ),
              ]),
            ),
          if (_mode == CameraMode.xray) _boxControls(),
          if (_mode == CameraMode.effect) _effectControls(),
          if (_mode == CameraMode.book) _hint(
              'Parmak birleştir: kitap seç · El kaydır: sayfa\n'
              'Başparmak: özeti oku · Yumruk: rafa koy'),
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

  Widget _view(double side) => Stack(children: [
        Positioned.fill(child: _video(side)),
        if (_mode == CameraMode.book)
          Positioned.fill(child: LibraryView(key: _library, widget.app)),
      ]);

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.5, color: MamiColors.muted)),
      );

  Widget _effectControls() => Column(children: [
        _hint('Avuç: ateş · İki avuç: mühür · Parmak birleştir: küre\n'
            'Yumruk→avuç: patlama · İki işaret parmağı: şimşek\n'
            'Tek işaret: iz · Yumruğu tut: sustur'),
        TextButton(
            onPressed: () {
              setState(() => _skeleton = !_skeleton);
              _send('skeleton ${_skeleton ? 1 : 0}');
            },
            child: Text(_skeleton ? 'İskeleti gizle' : '21 noktayı göster')),
      ]);

  Widget _video(double side) => ColoredBox(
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
                              if (_mode.helper != null) ...const [
                                SizedBox(height: 10),
                                Text('Hazırlanıyor…',
                                    style: TextStyle(color: Colors.white)),
                              ],
                            ]))
                      // Normal görüntü yalnız ekranda aynalanır; çekilen
                      // fotoğraftaki yazılar düz kalır. Diğer kip kareleri
                      // yardımcıdan zaten aynalı gelir.
                      : Transform.flip(
                          flipX: _mode.helper == null,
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
