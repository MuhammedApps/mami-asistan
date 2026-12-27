import 'dart:async';

import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';

/// Android'deki çevrimdışı dinleme servisini yönetir ve uyandırma
/// sözcüğünü süzer. Sözcük söylenmedikçe hiçbir metin işlenmez.
class WakeListener {
  static const _channel = MethodChannel('mami/wake');
  static const _events = EventChannel('mami/wake/events');

  final detector = WakeDetector();
  StreamSubscription<Object?>? _subscription;
  bool _paused = false;
  bool running = false;
  String? error;

  void Function(String command) onWake = (_) {};
  void Function() onChange = () {};

  Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> start(String word) async {
    detector.word = word;
    error = null;
    _subscription ??= _events.receiveBroadcastStream().listen((event) {
      final e = (event as Map).cast<String, Object?>();
      final value = '${e['value']}';
      switch (e['type']) {
        case 'text':
          if (_paused) return;
          final result = detector.feed(value);
          if (result != null) onWake(result.command);
        case 'state':
          running = value == 'listening';
          onChange();
        case 'error':
          error = value;
          running = false;
          onChange();
      }
    });
    try {
      if (!await available()) {
        error = 'Bu derlemede Türkçe dinleme modeli yok.';
      } else {
        await _channel.invokeMethod<void>('start');
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
    onChange();
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
    running = false;
    detector.reset();
    onChange();
  }

  /// Uygulama mikrofonu kullanırken veya konuşurken dinleme durur.
  Future<void> pause(bool value) async {
    if (_paused == value) return;
    _paused = value;
    try {
      await _channel.invokeMethod<void>('pause', value);
    } catch (_) {}
  }
}
