import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/capture.dart';

/// Telefonda tam ekran canlı kamera (bilgisayarda CameraPanel kullanılır); "Çek" o anki kareyi ek olarak döndürür.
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
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  String? _error;
  bool _taking = false;

  bool get _ready => _phone?.value.isInitialized == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
    _startPhone();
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
      final bytes = await (await _phone!.takePicture()).readAsBytes();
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
    if (state == AppLifecycleState.paused && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    _phone?.dispose();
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
                  : CameraPreview(_phone!),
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
