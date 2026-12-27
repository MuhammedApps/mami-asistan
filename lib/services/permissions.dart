import 'package:flutter/services.dart';

/// Android çalışma zamanı izinleri (sistem ayarlarında da görünür).
const permissionLabels = {
  'microphone': 'Mikrofon (sesli komut)',
  'camera': 'Kamera (fotoğraf ve QR)',
  'notifications': 'Bildirimler (hatırlatıcı ve dinleme)',
};

const _channel = MethodChannel('mami/device');

Future<Map<String, bool>> _call(String method) async {
  try {
    final result = await _channel.invokeMapMethod<String, bool>(method);
    return result ?? const {};
  } catch (_) {
    return const {};
  }
}

Future<Map<String, bool>> permissionStatus() => _call('permissionStatus');
Future<Map<String, bool>> requestPermissions() => _call('requestPermissions');

Future<void> openAppSettings() async {
  try {
    await _channel.invokeMethod<void>('openAppSettings');
  } catch (_) {}
}
