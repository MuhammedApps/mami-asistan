import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:mami_core/mami_core.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Kürenin hareketi için 0..1 arası ses düzeyi.
final audioLevel = ValueNotifier<double>(0);

abstract interface class VoiceInput {
  /// Konuşma bitince metni döndürür; iptal edilirse boş döner.
  Future<String> listen({void Function(String partial)? onPartial});

  /// Kaydı bitirip eldeki sesi işler.
  Future<void> finish();
  Future<void> cancel();
}

class VoiceException implements Exception {
  VoiceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Android sistem konuşma tanıyıcısı (tr-TR).
class AndroidVoiceInput implements VoiceInput {
  final _speech = SpeechToText();
  Completer<String>? _done;
  String _text = '';
  bool _ready = false;

  void _complete() {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(_text);
    audioLevel.value = 0;
  }

  @override
  Future<String> listen({void Function(String)? onPartial}) async {
    _text = '';
    if (!_ready) {
      _ready = await _speech.initialize(
        onStatus: (s) {
          if (s == 'done') _complete();
        },
        onError: (e) {
          final done = _done;
          if (done == null || done.isCompleted) return;
          if (e.errorMsg == 'error_no_match' ||
              e.errorMsg == 'error_speech_timeout') {
            _complete();
          } else {
            done.completeError(
                VoiceException('Ses tanıma hatası: ${e.errorMsg}'));
          }
        },
      );
    }
    if (!_ready) {
      throw VoiceException('Ses tanıma kullanılamıyor. Mikrofon iznini ve '
          'cihazdaki konuşma tanıma hizmetini kontrol edin.');
    }
    final done = _done = Completer<String>();
    await _speech.listen(
      onResult: (r) {
        _text = r.recognizedWords;
        onPartial?.call(_text);
        if (r.finalResult) _complete();
      },
      onSoundLevelChange: (db) =>
          audioLevel.value = ((db + 2) / 12).clamp(0.0, 1.0),
      listenOptions: SpeechListenOptions(
        localeId: 'tr_TR',
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(milliseconds: 1000),
      ),
    );
    return done.future.timeout(const Duration(seconds: 70), onTimeout: () {
      _speech.stop();
      return _text;
    });
  }

  @override
  Future<void> finish() => _speech.stop();

  @override
  Future<void> cancel() async {
    _text = '';
    await _speech.cancel();
    _complete();
  }
}

/// Linux mikrofonu: `arecord` ile 16 kHz ham ses.
Stream<List<int>> linuxMic() async* {
  final Process process;
  try {
    process = await Process.start(
        'arecord', ['-q', '-t', 'raw', '-f', 'S16_LE', '-r', '16000', '-c', '1']);
  } on ProcessException {
    throw VoiceException('"arecord" bulunamadı. alsa-utils paketini kurun.');
  }
  unawaited(process.stderr.drain<void>());
  try {
    yield* process.stdout;
  } finally {
    process.kill();
  }
}

/// Ham ses kaydeder, susunca [transcribe] ile yazıya döker (Linux'ta Gemini,
/// her iki platformda güçlü çevrim dışı motor).
class PcmVoiceInput implements VoiceInput {
  PcmVoiceInput(this.transcribe, this.mic, {this.maxSeconds = 60});
  final Future<String> Function(List<int> wav) transcribe;
  final Stream<List<int>> Function() mic;
  final int maxSeconds;

  static const rate = 16000;
  bool _cancelled = false;
  bool _stop = false;

  @override
  Future<String> listen({void Function(String)? onPartial}) async {
    _cancelled = false;
    _stop = false;
    final pcm = BytesBuilder();
    final gate = SpeechGate();
    await for (final chunk in mic()) {
      pcm.add(chunk);
      final level = rmsLevel(chunk);
      audioLevel.value = level;
      gate.add(level, chunk.length);
      const second = rate * 2;
      // Konuşmadan sonra 0,8 sn sessizlik, hiç konuşma yoksa 8 sn.
      if (_stop ||
          (gate.spoke && gate.silentBytes > second * 0.8) ||
          (!gate.spoke && pcm.length > second * 8) ||
          pcm.length > second * maxSeconds) {
        break;
      }
    }
    audioLevel.value = 0;
    if (_cancelled) return '';
    if (pcm.isEmpty) {
      throw VoiceException('Mikrofondan ses alınamadı.');
    }
    if (!gate.spoke) return '';
    onPartial?.call('Yazıya dökülüyor…');
    final text =
        await transcribe(wavFromPcm(normalizePcm(pcm.takeBytes()), rate));
    return _cancelled ? '' : text;
  }

  @override
  Future<void> finish() async => _stop = true;

  @override
  Future<void> cancel() async {
    _cancelled = true;
    _stop = true;
  }
}

/// Ortam gürültüsüne uyan konuşma algılayıcı: eşik, duyulan en sessiz
/// düzeye göre belirlenir; kısık mikrofonda da gürültülü odada da çalışır.
class SpeechGate {
  double _floor = 0.08;
  bool spoke = false;
  int silentBytes = 0;

  double get threshold => (_floor * 2.5 + 0.03).clamp(0.08, 0.24);

  void add(double level, int bytes) {
    // Taban hemen iner, yavaş yükselir.
    _floor = level < _floor ? level : _floor + (level - _floor) * 0.01;
    if (level > threshold) {
      spoke = true;
      silentBytes = 0;
    } else {
      silentBytes += bytes;
    }
  }
}

/// Kısık kaydı yükseltir (en çok 8 kat); tanıma doğruluğu artar.
Uint8List normalizePcm(Uint8List pcm) {
  final n = pcm.length ~/ 2;
  final data = ByteData.sublistView(pcm);
  var peak = 0;
  for (var i = 0; i < n; i++) {
    final v = data.getInt16(i * 2, Endian.little).abs();
    if (v > peak) peak = v;
  }
  if (peak == 0) return pcm;
  final gain = (29000 / peak).clamp(1.0, 8.0);
  final out = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    out.setInt16(
        i * 2,
        (data.getInt16(i * 2, Endian.little) * gain).round().clamp(-32768, 32767),
        Endian.little);
  }
  return out.buffer.asUint8List();
}

double rmsLevel(List<int> bytes) {
  if (bytes.length < 2) return 0;
  final data = ByteData.sublistView(Uint8List.fromList(bytes));
  var sum = 0.0;
  final n = bytes.length ~/ 2;
  for (var i = 0; i < n; i++) {
    final v = data.getInt16(i * 2, Endian.little) / 32768;
    sum += v * v;
  }
  return (sqrt(sum / n) * 6).clamp(0.0, 1.0);
}

Uint8List wavFromPcm(Uint8List pcm, int rate) {
  final header = ByteData(44);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      header.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, rate, Endian.little);
  header.setUint32(28, rate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .toBytes();
}

/// Android TTS motoru (çevrimdışı Türkçe ses yüklüyse internetsiz çalışır).
class AndroidSpeaker implements Speaker {
  AndroidSpeaker(this.rate, this.pitch, this.voice);
  final double Function() rate;
  final double Function() pitch;
  final String Function() voice;
  final _tts = FlutterTts();
  bool _ready = false;

  @override
  Future<void> speak(String text) async {
    if (!_ready) {
      final ok = await _tts.isLanguageAvailable('tr-TR');
      if (ok != true) throw VoiceException('Türkçe ses paketi yüklü değil.');
      await _tts.setLanguage('tr-TR');
      await _tts.awaitSpeakCompletion(true);
      var beat = false;
      _tts.setProgressHandler((text, start, end, word) {
        beat = !beat;
        audioLevel.value = beat ? 0.8 : 0.4;
      });
      _ready = true;
    }
    // Android'de 0.5 normal hızdır.
    await _tts.setSpeechRate(0.5 * rate());
    final name = voice();
    if (name.isNotEmpty) {
      await _tts.setVoice({'name': name, 'locale': 'tr-TR'});
    } else {
      await _tts.setLanguage('tr-TR');
    }
    await _tts.setPitch(pitch());
    try {
      // Motorun tek seferlik metin sınırı 4000 karakterdir.
      await _tts.speak(text.length > 3900 ? text.substring(0, 3900) : text);
    } finally {
      audioLevel.value = 0;
    }
  }

  /// Cihazda yüklü Türkçe seslerin adları.
  Future<List<String>> turkishVoices() async {
    final all = await _tts.getVoices as List? ?? const [];
    return [
      for (final v in all.cast<Map>())
        if ('${v['locale']}'.toLowerCase().startsWith('tr')) '${v['name']}'
    ]..sort();
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
    audioLevel.value = 0;
  }
}

/// Linux: espeak-ng (tamamen çevrimdışı).
class LinuxSpeaker implements Speaker {
  LinuxSpeaker(this.rate, this.pitch, {this.female});
  final bool Function()? female;
  final double Function() rate;
  final double Function() pitch;
  Process? _process;

  @override
  Future<void> speak(String text) async {
    await stop();
    final process = await Process.start(
        'espeak-ng', [
      '-v', female?.call() == true ? 'tr+f3' : 'tr+m3', '-s', '${(165 * rate()).round()}', //
      '-p', '${(50 * pitch()).round().clamp(0, 99)}', '--stdin'
    ]);
    _process = process;
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    process.stdin.add(utf8.encode(text));
    await process.stdin.close();
    await process.exitCode;
    if (identical(_process, process)) _process = null;
  }

  @override
  Future<void> stop() async {
    _process?.kill();
    _process = null;
  }
}
