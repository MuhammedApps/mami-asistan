import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mami_core/mami_core.dart';

enum AnimationLevel { full, low, off }

/// Kalın (erkek) ton. 1.0 motorun özgün sesidir.
const defaultPitch = 0.75;

class Settings {
  Settings(this.file);
  final File? file;

  String userName = '';
  String model = geminiDefaultModel;
  bool speakReplies = true;
  double speechRate = 1.0;
  double speechPitch = defaultPitch;
  /// Android ses adı; boşsa sistemin Türkçe sesi.
  String voiceName = '';
  bool fastReplies = true;
  bool linkEnabled = false;
  AnimationLevel animation = AnimationLevel.full;

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      userName = j['userName'] as String? ?? '';
      model = j['model'] as String? ?? geminiDefaultModel;
      speakReplies = j['speakReplies'] as bool? ?? true;
      speechRate = (j['speechRate'] as num? ?? 1).toDouble();
      speechPitch = (j['speechPitch'] as num? ?? defaultPitch).toDouble();
      voiceName = j['voiceName'] as String? ?? '';
      fastReplies = j['fastReplies'] as bool? ?? true;
      linkEnabled = j['linkEnabled'] as bool? ?? false;
      animation = AnimationLevel.values.asNameMap()[j['animation']] ??
          AnimationLevel.full;
    } catch (_) {}
  }

  Future<void> save() async {
    await file?.writeAsString(jsonEncode({
      'userName': userName,
      'model': model,
      'speakReplies': speakReplies,
      'speechRate': speechRate,
      'animation': animation.name,
      'speechPitch': speechPitch,
      'voiceName': voiceName,
      'fastReplies': fastReplies,
      'linkEnabled': linkEnabled,
    }));
  }
}

abstract interface class KeyStore {
  /// false ise anahtar yalnızca bu oturumda bellekte tutulur.
  bool get persistent;
  Future<String> read();
  Future<void> write(String key);
}

/// Android Keystore / Linux Secret Service (libsecret). Kasa yoksa anahtar
/// diske düz metin YAZILMAZ; yalnızca bellekte tutulur.
class SecureKeyStore implements KeyStore {
  SecureKeyStore([this._name = 'gemini_api_key']);
  final String _name;
  final _storage = const FlutterSecureStorage();
  String? _cache;

  @override
  bool persistent = true;

  @override
  Future<String> read() async {
    if (_cache != null) return _cache!;
    try {
      return _cache = await _storage.read(key: _name) ?? '';
    } catch (_) {
      persistent = false;
      return '';
    }
  }

  @override
  Future<void> write(String key) async {
    _cache = key.trim();
    try {
      if (_cache!.isEmpty) {
        await _storage.delete(key: _name);
      } else {
        await _storage.write(key: _name, value: _cache);
      }
      persistent = true;
    } catch (_) {
      persistent = false;
    }
  }
}
