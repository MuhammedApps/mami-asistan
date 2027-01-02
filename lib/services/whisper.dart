import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'voice.dart';

const _base =
    'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main';

/// Güçlü çevrim dışı dinleme modeli (OpenAI Whisper "small", int8).
/// Bir kez indirilir; sonrası tamamen cihazda, internetsiz çalışır.
class DeepModel {
  DeepModel(this.directory, {this.base = _base, this.files = whisperFiles});
  final Directory directory;
  final String base;

  /// Dosya adı → yaklaşık boyut (ilerleme çubuğu ve sağlamlık denetimi için).
  final Map<String, int> files;

  static const whisperFiles = {
    'small-encoder.int8.onnx': 112442483,
    'small-decoder.int8.onnx': 262226114,
    'small-tokens.txt': 816730,
  };
  int get totalBytes => files.values.fold(0, (a, b) => a + b);

  File _file(String name) => File('${directory.path}/$name');

  bool get installed => files.entries.every((e) {
        final f = _file(e.key);
        return f.existsSync() && f.lengthSync() > e.value ~/ 2;
      });

  /// Eksik dosyaları indirir; yarım kalan dosya kullanılmaz.
  Future<void> download(void Function(double progress) onProgress) async {
    await directory.create(recursive: true);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    var before = 0;
    try {
      for (final entry in files.entries) {
        final target = _file(entry.key);
        if (target.existsSync() && target.lengthSync() > entry.value ~/ 2) {
          before += entry.value;
          continue;
        }
        final request = await client.getUrl(Uri.parse('$base/${entry.key}'));
        final response = await request.close();
        if (response.statusCode != 200) {
          throw VoiceException('Model indirilemedi (${response.statusCode}).');
        }
        final part = File('${target.path}.part');
        final sink = part.openWrite();
        var received = 0;
        try {
          await for (final chunk
              in response.timeout(const Duration(seconds: 60))) {
            sink.add(chunk);
            received += chunk.length;
            onProgress(
                ((before + received) / totalBytes).clamp(0.0, 1.0).toDouble());
          }
        } finally {
          await sink.close();
        }
        final expected = response.contentLength;
        if ((expected > 0 && received != expected) ||
            received <= entry.value ~/ 2) {
          throw VoiceException('İndirme yarım kaldı; yeniden deneyin.');
        }
        await part.rename(target.path);
        before += entry.value;
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> delete() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

/// Kadın sesi: Supertonic 3 (Open RAIL-M), Türkçe konuşur, cihazda çalışır.
DeepModel femaleVoiceModel(Directory directory) => DeepModel(directory,
    base: 'https://huggingface.co/csukuangfj2/'
        'sherpa-onnx-supertonic-3-tts-int8-2026-05-11/resolve/'
        'cca5a0e6c96e1d2c720986bf7e75fcc81dee3ae4',
    files: const {
      'duration_predictor.int8.onnx': 3700147,
      'text_encoder.int8.onnx': 36416150,
      'vector_estimator.int8.onnx': 78400833,
      'vocoder.int8.onnx': 25991073,
      'tts.json': 8253,
      'unicode_indexer.bin': 262144,
      'voice.bin': 517168,
    });

/// Whisper'ı ayrı iş parçacığında çalıştırır; model bir kez yüklenir.
class DeepRecognizer {
  DeepRecognizer(this.model);
  final DeepModel model;
  Future<SendPort>? _worker;
  Isolate? _isolate;

  Future<SendPort> _start() async {
    final ready = ReceivePort();
    _isolate = await Isolate.spawn(
        _run, (ready.sendPort, model.directory.path));
    final first = await ready.first;
    if (first is! SendPort) {
      _worker = null;
      throw VoiceException('$first');
    }
    return first;
  }

  /// Açılışta yüklenirse ilk komut beklemez.
  Future<void> warmUp() async {
    if (!model.installed) return;
    try {
      await (_worker ??= _start());
    } catch (_) {}
  }

  Future<String> transcribe(List<int> wav) async {
    final worker = await (_worker ??= _start());
    final reply = ReceivePort();
    worker.send((Uint8List.fromList(wav), reply.sendPort));
    final (ok, text) = await reply.first as (bool, String);
    if (!ok) throw VoiceException(text);
    return text;
  }

  void dispose() {
    _isolate?.kill();
    _isolate = null;
    _worker = null;
  }
}

void _run((SendPort, String) args) {
  final (ready, dir) = args;
  final sherpa.OfflineRecognizer recognizer;
  try {
    sherpa.initBindings();
    recognizer = sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
            whisper: sherpa.OfflineWhisperModelConfig(
                encoder: '$dir/small-encoder.int8.onnx',
                decoder: '$dir/small-decoder.int8.onnx',
                language: 'tr',
                task: 'transcribe',
                // Kısa komutlarda doğruluğu belirgin artırır.
                tailPaddings: 1000),
            tokens: '$dir/small-tokens.txt',
            numThreads: Platform.numberOfProcessors.clamp(2, 4),
            debug: false)));
  } catch (e) {
    ready.send('Dinleme modeli açılamadı: $e');
    return;
  }
  final input = ReceivePort();
  input.listen((message) {
    final (wav, reply) = message as (Uint8List, SendPort);
    try {
      final data = ByteData.sublistView(wav, 44);
      final samples = Float32List(data.lengthInBytes ~/ 2);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
      }
      final stream = recognizer.createStream();
      stream.acceptWaveform(samples: samples, sampleRate: 16000);
      recognizer.decode(stream);
      final text = recognizer.getResult(stream).text.trim();
      stream.free();
      reply.send((true, text));
    } catch (e) {
      reply.send((false, 'Ses yazıya dökülemedi: $e'));
    }
  });
  ready.send(input.sendPort);
}

/// Android: 16 kHz ham ses (MainActivity "mami/mic" kanalı).
Stream<List<int>> androidMic() async* {
  final allowed = await const MethodChannel('mami/device')
      .invokeMethod<bool>('microphone');
  if (allowed != true) {
    throw VoiceException('Mikrofon izni verilmedi.');
  }
  yield* const EventChannel('mami/mic')
      .receiveBroadcastStream()
      .map((e) => e as Uint8List);
}
