import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../services/capture.dart';

/// Canlı kamera görüntüsü; "Çek" o anki kareyi ek olarak döndürür.
/// Ekran kapanınca kamera bırakılır.
class CameraScreen extends StatefulWidget {
  const CameraScreen(this.captures, {super.key});
  final CaptureService captures;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _phone;
  Process? _ffmpeg;
  final _frame = ValueNotifier<Uint8List?>(null);
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  String? _error;
  bool _taking = false;

  bool get _ready =>
      _phone?.value.isInitialized == true || _frame.value != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
    Platform.isAndroid ? _startPhone() : _startDesktop();
  }

  Future<void> _startPhone() async {
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        final back = _cameras.indexWhere(
            (c) => c.lensDirection == CameraLensDirection.back);
        if (back > 0) _index = back;
      }
      final controller = CameraController(
          _cameras[_index], ResolutionPreset.high,
          enableAudio: false);
      _phone = controller;
      await controller.initialize();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Kamera açılamadı. Kamera iznini kontrol edin.');
      }
    }
  }

  Future<void> _startDesktop() async {
    try {
      final process = await Process.start('ffmpeg', [
        '-hide_banner', '-loglevel', 'error', '-f', 'v4l2', //
        '-i', '/dev/video0', '-vf', "scale='min(1280,iw)':-2,fps=12",
        '-q:v', '5', '-f', 'mjpeg', 'pipe:1'
      ]);
      if (!mounted) {
        process.kill();
        return;
      }
      _ffmpeg = process;
      unawaited(process.stderr.drain<void>());
      final splitter = JpegSplitter();
      process.stdout.listen((chunk) {
        final frames = splitter.add(chunk);
        if (frames.isEmpty || !mounted) return;
        final first = _frame.value == null;
        _frame.value = frames.last;
        if (first) setState(() {});
      });
      unawaited(process.exitCode.then((code) {
        if (mounted) {
          setState(() {
            _frame.value = null;
            _error = 'Kameraya erişilemedi (/dev/video0).';
          });
        }
      }));
    } on ProcessException {
      if (mounted) setState(() => _error = 'Kamera için "ffmpeg" paketini kurun.');
    }
  }

  Future<void> _switch() async {
    final old = _phone;
    setState(() => _phone = null);
    await old?.dispose();
    _index = (_index + 1) % _cameras.length;
    await _startPhone();
  }

  Future<void> _take() async {
    if (_taking) return;
    setState(() => _taking = true);
    try {
      final bytes = Platform.isAndroid
          ? await (await _phone!.takePicture()).readAsBytes()
          : _frame.value!;
      final file = await widget.captures.saveBytes('foto.jpg', bytes);
      if (mounted) Navigator.pop(context, file);
    } catch (e) {
      if (mounted) {
        setState(() {
          _taking = false;
          _error = 'Fotoğraf alınamadı: $e';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Arka planda kamera açık bırakılmaz.
    if (Platform.isAndroid && state == AppLifecycleState.paused && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    _ffmpeg?.kill();
    _phone?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('Canlı kamera'), actions: [
          if (_cameras.length > 1)
            IconButton(
                tooltip: 'Kamerayı değiştir',
                onPressed: _switch,
                icon: const Icon(Icons.cameraswitch)),
        ]),
        body: Center(
          child: _error != null
              ? Text(_error!, textAlign: TextAlign.center)
              : !_ready
                  ? const CircularProgressIndicator()
                  : Platform.isAndroid
                      ? CameraPreview(_phone!)
                      : ValueListenableBuilder(
                          valueListenable: _frame,
                          builder: (context, frame, _) => frame == null
                              ? const SizedBox()
                              : Image.memory(frame, gaplessPlayback: true),
                        ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: _ready && _error == null
            ? FloatingActionButton.large(
                tooltip: 'Çek',
                onPressed: _take,
                child: const Icon(Icons.camera_alt))
            : null,
      );
}
