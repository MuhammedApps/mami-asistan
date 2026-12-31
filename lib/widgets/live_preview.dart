import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/camera_control.dart';
import '../services/capture.dart';

/// Telefonda canlı sohbet sırasında küçük kamera görüntüsü.
class LivePreview extends StatefulWidget {
  const LivePreview(this.control, {super.key});
  final CameraControl control;

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> with WidgetsBindingObserver {
  CameraController? _camera;
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.control.grab = _grab;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
    _start();
  }

  Future<void> _start() async {
    try {
      if (_cameras.isEmpty) _cameras = await availableCameras();
      final camera = CameraController(_cameras[_index], ResolutionPreset.medium,
          enableAudio: false);
      await camera.initialize();
      if (!mounted) {
        await camera.dispose();
        return;
      }
      setState(() {
        _camera = camera;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _stop() async {
    final old = _camera;
    _camera = null;
    if (mounted) setState(() {});
    await old?.dispose();
  }

  Future<Uint8List?> _grab() async {
    final camera = _camera;
    if (camera == null || camera.value.isTakingPicture) return null;
    return (await camera.takePicture()).readAsBytes();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Arka planda kamera açık bırakılmaz.
    if (state == AppLifecycleState.paused) _stop();
    if (state == AppLifecycleState.resumed && _camera == null) _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.control.grab = null;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return GestureDetector(
      // Dokununca ön/arka kamera değişir.
      onTap: () async {
        if (_cameras.length < 2) return;
        await _stop();
        _index = (_index + 1) % _cameras.length;
        await _start();
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 110,
          height: 150,
          child: camera == null
              ? Center(
                  child: _failed
                      ? const Icon(Icons.videocam_off)
                      : const CircularProgressIndicator())
              : CameraPreview(camera),
        ),
      ),
    );
  }
}
