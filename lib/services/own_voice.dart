import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'engine.dart';
import 'voice.dart';
import 'wake.dart';

/// Mikrofon düğmesi için MAMI'nin kendi motoru.
class OwnVoiceInput implements VoiceInput {
  OwnVoiceInput(this.wake);
  final WakeListener wake;

  @override
  Future<String> listen({void Function(String partial)? onPartial}) async {
    try {
      return await wake.dictate(onPartial: onPartial);
    } on StateError catch (e) {
      throw VoiceException(e.message);
    }
  }

  @override
  Future<void> finish() async => wake.finishDictation();

  @override
  Future<void> cancel() async => wake.cancelDictation();
}

/// Güçlü çevrim dışı model indirilmiş ve açıksa onu kullanır; yoksa ya da hata
/// verirse [fallback] devreye girer.
class DeepVoiceInput implements VoiceInput {
  DeepVoiceInput(this.useDeep, this.deep, this.fallback);
  final bool Function() useDeep;
  final VoiceInput deep, fallback;
  VoiceInput? _active;
  bool _cancelled = false;

  @override
  Future<String> listen({void Function(String partial)? onPartial}) async {
    _cancelled = false;
    if (useDeep()) {
      try {
        return await (_active = deep).listen(onPartial: onPartial);
      } catch (_) {
        if (_cancelled) return '';
      }
    }
    return (_active = fallback).listen(onPartial: onPartial);
  }

  @override
  Future<void> finish() async => _active?.finish();

  @override
  Future<void> cancel() async {
    _cancelled = true;
    await _active?.cancel();
  }
}

/// Ayara göre kendi motorunu veya sistemin/Gemini'nin tanıyıcısını kullanır.
/// Güçlü (internetli) tanıyıcı açıksa ve internet varsa onu, değilse MAMI'nin
/// kendi motorunu kullanır. Güçlü tanıyıcı hata verirse de kendi motoruna döner.
class SwitchingVoiceInput implements VoiceInput {
  SwitchingVoiceInput(this.useSystem, this.own, this.system);
  final Future<bool> Function() useSystem;
  final VoiceInput own, system;
  VoiceInput? _active;
  bool _cancelled = false;

  @override
  Future<String> listen({void Function(String partial)? onPartial}) async {
    _cancelled = false;
    if (await useSystem()) {
      try {
        return await (_active = system).listen(onPartial: onPartial);
      } catch (_) {
        if (_cancelled) return '';
      }
    }
    return (_active = own).listen(onPartial: onPartial);
  }

  @override
  Future<void> finish() async => _active?.finish();

  @override
  Future<void> cancel() async {
    _cancelled = true;
    await _active?.cancel();
  }
}

/// MAMI'nin kendi sesi (Piper "fahrettin", erkek). Cihazda üretilir; iki
/// platformda aynıdır. Model yoksa veya hata olursa sistem sesine döner.
class OwnSpeaker implements Speaker {
  OwnSpeaker(this.useOwn, this.rate, this.system);
  final bool Function() useOwn;
  final double Function() rate;
  final Speaker system;

  static const _channel = MethodChannel('mami/wake');
  Future<SendPort?>? _worker;
  Future<SendPort?>? _femaleWorker;

  /// Kadın sesi isteniyor ve indirilmişse klasörü.
  Directory? Function()? female;

  Future<SendPort?> _voice() async {
    final directory = female?.call();
    if (directory != null) {
      return _femaleWorker ??= _start(directory.path);
    }
    return useOwn() ? await (_worker ??= _start()) : null;
  }
  Process? _player;
  Timer? _beat;
  int _generation = 0;

  /// Son hata (Ayarlar'da gösterilir).
  String? error;

  /// Ses modeli açılışta yüklenir; ilk yanıt beklemez.
  Future<void> warmUp() async {
    await _voice();
  }

  Future<SendPort?> _start([String? female]) async {
    try {
      final String directory;
      if (female != null) {
        directory = female;
      } else if (Platform.isAndroid) {
        directory = (await _channel.invokeMethod<String>('unpack', 'voice-tr'))!;
      } else {
        directory = bundlePath('data/models/voice-tr');
      }
      if (!await Directory(directory).exists()) {
        throw VoiceException('MAMI sesi bu derlemede yok.');
      }
      final ready = ReceivePort();
      await Isolate.spawn(_synthesize, (ready.sendPort, directory));
      final first = await ready.first;
      if (first is! SendPort) throw VoiceException('$first');
      return first;
    } catch (e) {
      error = '$e';
      return null;
    }
  }

  @override
  Future<void> speak(String text) async {
    final stopped = stop();
    final generation = _generation;
    await stopped;
    if (generation != _generation) return;
    final worker = await _voice();
    if (worker == null) return system.speak(text);
    final temp = await getTemporaryDirectory();
    var index = 0;
    try {
      for (final sentence in splitSentences(text)) {
        if (generation != _generation) return;
        final path = '${temp.path}/mami_ses_${index++ % 4}.wav';
        final reply = ReceivePort();
        worker.send((sentence, rate(), path, reply.sendPort));
        final ok = await reply.first as bool;
        if (generation != _generation) return;
        if (ok) await _play(path);
      }
    } catch (e) {
      error = '$e';
      if (generation == _generation) await system.speak(text);
    } finally {
      _quiet();
    }
  }

  Future<void> _play(String path) async {
    var high = false;
    _beat ??= Timer.periodic(const Duration(milliseconds: 180), (_) {
      high = !high;
      audioLevel.value = high ? 0.8 : 0.35;
    });
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('play', path);
    } else {
      final player = _player = await Process.start('aplay', ['-q', path]);
      unawaited(player.stdout.drain<void>());
      unawaited(player.stderr.drain<void>());
      await player.exitCode;
    }
  }

  void _quiet() {
    _beat?.cancel();
    _beat = null;
    audioLevel.value = 0;
  }

  @override
  Future<void> stop() async {
    _generation++;
    _player?.kill();
    _player = null;
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('stopPlay');
      } catch (_) {}
    }
    _quiet();
    await system.stop();
  }
}

/// Ses üretimi arayüzü dondurmasın diye ayrı iş parçacığında yapılır.
void _synthesize((SendPort, String) args) {
  final (ready, directory) = args;
  final sherpa.OfflineTts tts;
  // voice.bin yalnızca kadın sesi modelinde (Supertonic) vardır.
  final supertonic = File('$directory/voice.bin').existsSync();
  try {
    sherpa.initBindings();
    final sherpa.OfflineTtsModelConfig config;
    if (supertonic) {
      config = sherpa.OfflineTtsModelConfig(
          supertonic: sherpa.OfflineTtsSupertonicModelConfig(
              durationPredictor: '$directory/duration_predictor.int8.onnx',
              textEncoder: '$directory/text_encoder.int8.onnx',
              vectorEstimator: '$directory/vector_estimator.int8.onnx',
              vocoder: '$directory/vocoder.int8.onnx',
              ttsJson: '$directory/tts.json',
              unicodeIndexer: '$directory/unicode_indexer.bin',
              voiceStyle: '$directory/voice.bin'),
          numThreads: 2);
    } else {
      final model = Directory(directory)
          .listSync()
          .firstWhere((f) => f.path.endsWith('.onnx'))
          .path;
      config = sherpa.OfflineTtsModelConfig(
          vits: sherpa.OfflineTtsVitsModelConfig(
              model: model,
              tokens: '$directory/tokens.txt',
              dataDir: '$directory/espeak-ng-data'),
          numThreads: 2);
    }
    tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(model: config));
  } catch (e) {
    ready.send('MAMI sesi açılamadı: $e');
    return;
  }
  final input = ReceivePort();
  input.listen((message) {
    final (text, speed, path, reply) =
        message as (String, double, String, SendPort);
    try {
      final audio = supertonic
          ? tts.generateWithConfig(
              text: text,
              config: sherpa.OfflineTtsGenerationConfig(
                  sid: 1,
                  speed: speed,
                  numSteps: 6,
                  extra: const {'lang': 'tr'}))
          : tts.generate(text: text, speed: speed);
      reply.send(audio.samples.isNotEmpty &&
          sherpa.writeWave(
              filename: path,
              samples: audio.samples,
              sampleRate: audio.sampleRate));
    } catch (_) {
      reply.send(false);
    }
  });
  ready.send(input.sendPort);
}
