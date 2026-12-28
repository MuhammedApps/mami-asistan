import 'package:flutter/services.dart';

/// Android çalışma zamanı izinleri (sistem ayarlarında da görünür).
const permissionLabels = {
  'microphone': 'Mikrofon (sesli komut)',
  'camera': 'Kamera (fotoğraf ve QR)',
  'notifications': 'Bildirimler (hatırlatıcı ve dinleme)',
  'contacts': 'Rehber (arama ve mesaj için)',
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

/// "Diğer uygulamaların üzerinde göster": uygulama arkadayken "Hey MAMI" ile
/// arama, harita gibi ekranları açabilmek için. İsteğe bağlıdır.
Future<bool> overlayAllowed() async {
  try {
    return await _channel.invokeMethod<bool>('overlayStatus') ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> openOverlaySettings() async {
  try {
    await _channel.invokeMethod<void>('openOverlaySettings');
  } catch (_) {}
}

Future<void> openAppSettings() async {
  try {
    await _channel.invokeMethod<void>('openAppSettings');
  } catch (_) {}
}
