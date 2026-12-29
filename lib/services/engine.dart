import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:mami_core/vosk.dart';

/// Uygulamayla gelen kitaplık ve modellerin Linux'taki yeri.
String bundlePath(String relative) =>
    '${File(Platform.resolvedExecutable).parent.path}/$relative';

/// MAMI'nin kendi çevrimdışı dinleme motoru.
/// Olay türleri: text, partial, state (listening|stopped), error.
typedef SpeechEvent = ({String type, String value});

abstract interface class SpeechEngine {
  Stream<SpeechEvent> get events;
  Future<bool> available();
  Future<void> start([String? word]);
  Future<void> stop();

  /// Arayüz kapalıyken duyulup uygulamayı açtıran cümle.
  Future<String?> pending();

  /// Mikrofonu geçici olarak bırakır.
  Future<void> pause(bool value);
}

/// Android: ön plan servisinde çalışan Vosk.
class AndroidSpeechEngine implements SpeechEngine {
  static const _channel = MethodChannel('mami/wake');
  static const _events = EventChannel('mami/wake/events');

  @override
  late final Stream<SpeechEvent> events =
      _events.receiveBroadcastStream().map((event) {
    final e = (event as Map).cast<String, Object?>();
    return (type: '${e['type']}', value: '${e['value']}');
  });

  @override
  Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> start([String? word]) =>
      _channel.invokeMethod<void>('start', word);

  @override
  Future<String?> pending() => _channel.invokeMethod<String>('pending');

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  @override
  Future<void> pause(bool value) =>
      _channel.invokeMethod<void>('pause', value);
}

/// Linux: `arecord` sesi ayrı bir iş parçacığında Vosk'a verilir.
class LinuxSpeechEngine implements SpeechEngine {
  final _controller = StreamController<SpeechEvent>.broadcast();
  String get _library => bundlePath('lib/libvosk.so');
  String get _model => bundlePath('data/models/model-tr');

  SendPort? _worker;
  ReceivePort? _port;
  Process? _record;
  bool _paused = false;
  bool _running = false;

  @override
  Stream<SpeechEvent> get events => _controller.stream;

  @override
  Future<bool> available() async =>
      File(_library).existsSync() && Directory(_model).existsSync();

  @override
  Future<String?> pending() async => null;

  @override
  Future<void> start([String? word]) async {
    if (_running) return;
    _running = true;
    if (_worker == null) {
      final port = _port = ReceivePort();
      final ready = Completer<bool>();
      port.listen((message) {
        if (message is SendPort) {
          _worker = message;
          ready.complete(true);
          return;
        }
        final (type, value) = message as (String, String);
        if (!ready.isCompleted) ready.complete(false);
        if (_running) _controller.add((type: type, value: value));
      });
      await Isolate.spawn(_recognize, (port.sendPort, _library, _model));
      if (!await ready.future) {
        // Model açılamadı; sonraki denemede yeniden yüklensin.
        _worker = null;
        _port?.close();
        _port = null;
        await stop();
        return;
      }
    }
    if (!_paused) await _startRecording();
    _controller.add((type: 'state', value: 'listening'));
  }

  Future<void> _startRecording() async {
    if (_record != null || !_running) return;
    try {
      final process = await Process.start('arecord',
          ['-q', '-t', 'raw', '-f', 'S16_LE', '-r', '16000', '-c', '1']);
      if (_paused || !_running || _record != null) {
        process.kill();
        return;
      }
      _record = process;
      unawaited(process.stderr.drain<void>());
      process.stdout.listen((chunk) =>
          _worker?.send(chunk is Uint8List ? chunk : Uint8List.fromList(chunk)));
      unawaited(process.exitCode.then((_) {
        if (identical(_record, process)) {
          _record = null;
          _controller.add((type: 'error', value: 'Mikrofon kaydı durdu.'));
        }
      }));
    } on ProcessException {
      _controller.add((
        type: 'error',
        value: '"arecord" bulunamadı. alsa-utils paketini kurun.'
      ));
    }
  }

  void _stopRecording() {
    final process = _record;
    _record = null;
    process?.kill();
  }

  @override
  Future<void> pause(bool value) async {
    _paused = value;
    if (value) {
      _stopRecording();
    } else if (_worker != null) {
      await _startRecording();
    }
  }

  @override
  Future<void> stop() async {
    // Model bellekte kalır: sonraki dinleme beklemeden başlar.
    _running = false;
    _stopRecording();
    _controller.add((type: 'state', value: 'stopped'));
  }
}

void _recognize((SendPort, String, String) args) {
  final (out, library, model) = args;
  final VoskRecognizer recognizer;
  try {
    recognizer = VoskRecognizer.open(library, model);
  } catch (e) {
    out.send(('error', '$e'));
    return;
  }
  final input = ReceivePort();
  var last = '';
  input.listen((message) {
    if (message == null) {
      recognizer.close();
      input.close();
      return;
    }
    final heard = recognizer.accept(message as Uint8List);
    if (heard.isFinal) {
      last = '';
      if (heard.text.isNotEmpty) out.send(('text', heard.text));
    } else if (heard.text != last) {
      last = heard.text;
      out.send(('partial', heard.text));
    }
  });
  out.send(input.sendPort);
}
