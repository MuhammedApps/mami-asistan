import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/capture.dart';
import '../services/link.dart';
import '../theme.dart';

/// Telefon: kamera görüntüsünü eşleşen bilgisayara canlı gönderir. Ekran
/// kapanınca veya uygulama arka plana geçince yayın durur.
class StreamScreen extends StatefulWidget {
  const StreamScreen(this.link, {super.key});
  final LinkService link;

  @override
  State<StreamScreen> createState() => _StreamScreenState();
}

class _StreamScreenState extends State<StreamScreen>
    with WidgetsBindingObserver {
  static const _device = MethodChannel('mami/device');
  CameraController? _camera;
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  bool _busy = false;
  bool _closed = false;
  String _status = 'Bağlanıyor…';
  DateTime _last = DateTime(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
    _start();
  }

  Future<void> _start() async {
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        final back = _cameras.indexWhere(
            (c) => c.lensDirection == CameraLensDirection.back);
        if (back > 0) _index = back;
      }
      final camera = CameraController(_cameras[_index], ResolutionPreset.medium,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.nv21);
      await camera.initialize();
      if (!mounted || _closed) {
        await camera.dispose();
        return;
      }
      _camera = camera;
      await camera.startImageStream(_frame);
      setState(() {});
    } catch (e) {
      if (mounted) setState(() => _status = 'Kamera açılamadı: $e');
    }
  }

  /// En fazla saniyede 10 kare; önceki gönderilmeden yenisi alınmaz.
  Future<void> _frame(CameraImage image) async {
    final now = DateTime.now();
    if (_busy || _closed || now.difference(_last).inMilliseconds < 100) return;
    _busy = true;
    _last = now;
    try {
      final jpeg = await _device.invokeMethod<Uint8List>('jpeg', {
        'bytes': image.planes.first.bytes,
        'width': image.width,
        'height': image.height,
        'rotation': _cameras[_index].sensorOrientation,
      });
      if (jpeg == null || _closed) return;
      final wanted = await widget.link.sendFrame(jpeg);
      if (!mounted || _closed) return;
      if (wanted == false) {
        _closed = true;
        Navigator.pop(context);
      } else {
        setState(() => _status = wanted == null
            ? 'Bilgisayara ulaşılamıyor'
            : 'Bilgisayara canlı aktarılıyor');
      }
    } catch (e) {
      if (mounted) setState(() => _status = '$e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _switch() async {
    final old = _camera;
    setState(() => _camera = null);
    await old?.dispose();
    _index = (_index + 1) % _cameras.length;
    await _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted && !_closed) {
      _closed = true;
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    _camera?.dispose();
    unawaited(widget.link.sendFrame(Uint8List(0)));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('Bilgisayara canlı yayın'), actions: [
          if (_cameras.length > 1)
            IconButton(
                tooltip: 'Kamerayı değiştir',
                onPressed: _switch,
                icon: const Icon(Icons.cameraswitch)),
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_status, style: const TextStyle(color: MamiColors.cyan)),
          ),
          Expanded(
              child: Center(
                  child: _camera?.value.isInitialized == true
                      ? CameraPreview(_camera!)
                      : const CircularProgressIndicator())),
        ]),
      );
}

/// Bilgisayar: telefonun kamerasından gelen canlı görüntü.
class RemoteCameraScreen extends StatelessWidget {
  const RemoteCameraScreen(this.link, this.captures, {super.key, this.onSaved});
  final LinkService link;
  final CaptureService captures;
  final void Function(File file)? onSaved;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('Telefon kamerası (canlı)')),
        body: ValueListenableBuilder(
          valueListenable: link.remoteFrame,
          builder: (context, frame, _) => Center(
              child: frame == null
                  ? const Text('Yayın durdu.')
                  : Image.memory(frame, gaplessPlayback: true)),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.camera_alt),
            label: const Text('Kareyi kaydet'),
            onPressed: () async {
              final frame = link.remoteFrame.value;
              if (frame == null) return;
              final file = await captures.saveBytes('telefon.jpg', frame);
              onSaved?.call(File(file.path));
            }),
      );
}
