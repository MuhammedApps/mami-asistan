import 'dart:async';

import 'package:mami_core/mami_core.dart';

import 'engine.dart';

/// Kendi dinleme motorunu yönetir: uyandırma sözcüğünü süzer ve mikrofon
/// düğmesiyle yapılan yazdırmayı alır. Sözcük söylenmedikçe metin işlenmez.
class WakeListener {
  WakeListener(this.engine);
  final SpeechEngine engine;

  final detector = WakeDetector();
  StreamSubscription<SpeechEvent>? _subscription;
  bool _paused = false;

  /// Uyandırma açık mı (yazdırma bittiğinde motor kapatılsın mı)?
  bool _wanted = false;
  bool running = false;
  String? error;

  Completer<String>? _dictation;
  Timer? _timeout, _retry;
  String _partial = '';
  void Function(String)? _onPartial;

  void Function(String command) onWake = (_) {};
  void Function() onChange = () {};

  /// MAMI konuşurken "dur" denirse.
  void Function() onStop = () {};
  bool _speaking = false;
  DateTime _quietAfter = DateTime(0);

  /// Konuşma sırasında yalnızca "dur/sus" dinlenir; bitince kendi sesinin
  /// yankısı komut sanılmasın diye kısa bir süre daha beklenir.
  set speaking(bool value) {
    if (_speaking && !value) {
      _quietAfter = DateTime.now().add(const Duration(milliseconds: 900));
    }
    _speaking = value;
  }

  Future<bool> available() => engine.available();

  Future<bool> _run() async {
    error = null;
    _subscription ??= engine.events.listen(_event);
    try {
      if (!await engine.available()) {
        error = 'Bu derlemede Türkçe dinleme modeli yok.';
        return false;
      }
      await engine.start([detector.word, ...detector.aliases].join('|'));
      return true;
    } catch (e) {
      error = '$e';
      return false;
    }
  }

  void _event(SpeechEvent e) {
    switch (e.type) {
      case 'partial':
        if (_dictation != null) {
          // Aynı ara metin yinelenirse konuşma bitmiş demektir.
          if (e.value == _partial) return;
          _partial = e.value;
          _onPartial?.call(e.value);
          _arm(const Duration(milliseconds: 800));
        }
      case 'text':
        if (_dictation != null) {
          _finish(e.value);
        } else if (_speaking) {
          if (isStopPhrase(e.value)) onStop();
        } else if (!_paused && _wanted && DateTime.now().isAfter(_quietAfter)) {
          final result = detector.feed(e.value);
          if (result != null) onWake(result.command);
        }
      case 'state':
        running = e.value == 'listening';
        onChange();
      case 'error':
        error = e.value;
        running = false;
        if (_dictation != null) _finish(_partial);
        // Dinleme sabit kalsın: mikrofon koparsa yeniden denenir.
        _retry?.cancel();
        _retry = Timer(const Duration(seconds: 5), () {
          if (_wanted) unawaited(_run());
        });
        onChange();
    }
  }

  Future<void> start(String word) async {
    detector.word = word;
    _wanted = true;
    if (await _run()) {
      try {
        final heard = await engine.pending();
        final result = heard == null ? null : detector.feed(heard);
        if (result != null) onWake(result.command);
      } catch (_) {}
    }
    onChange();
  }

  Future<void> stop() async {
    _wanted = false;
    detector.reset();
    if (_dictation == null) await _shutdown();
    onChange();
  }

  Future<void> _shutdown() async {
    try {
      await engine.stop();
    } catch (_) {}
    running = false;
  }

  /// Uygulama konuşurken (veya başka tanıyıcı mikrofonu kullanırken) durur.
  Future<void> pause(bool value) async {
    if (_paused == value) return;
    _paused = value;
    try {
      await engine.pause(value);
    } catch (_) {}
  }

  void _arm(Duration d) {
    _timeout?.cancel();
    _timeout = Timer(d, () => _finish(_partial));
  }

  void _finish(String text) {
    final done = _dictation;
    if (done == null) return;
    _dictation = null;
    _timeout?.cancel();
    _onPartial = null;
    if (!done.isCompleted) done.complete(text);
    detector.reset();
    if (!_wanted) unawaited(_shutdown());
  }

  /// Bir cümle dinler ve metnini döndürür.
  Future<String> dictate({void Function(String)? onPartial}) async {
    _finish('');
    final done = _dictation = Completer<String>();
    _partial = '';
    _onPartial = onPartial;
    await pause(false);
    if (!await _run()) {
      final message = error ?? 'Dinleme başlatılamadı.';
      _finish('');
      throw StateError(message);
    }
    // İlk açılışta model yüklenmesi birkaç saniye sürebilir.
    if (_dictation == done) _arm(const Duration(seconds: 20));
    return done.future;
  }

  void finishDictation() => _finish(_partial);
  void cancelDictation() => _finish('');
}
