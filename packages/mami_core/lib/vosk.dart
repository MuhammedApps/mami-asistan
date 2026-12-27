/// Vosk'un (çevrimdışı konuşma tanıma) küçük C arayüzü. Linux'ta MAMI'nin
/// kendi dinleme motoru bunu kullanır; Android'de Java kitaplığı kullanılır.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _NewModel = Pointer<Void> Function(Pointer<Utf8>);
typedef _FreeC = Void Function(Pointer<Void>);
typedef _Free = void Function(Pointer<Void>);
typedef _NewRecC = Pointer<Void> Function(Pointer<Void>, Float);
typedef _NewRec = Pointer<Void> Function(Pointer<Void>, double);
typedef _AcceptC = Int32 Function(Pointer<Void>, Pointer<Uint8>, Int32);
typedef _Accept = int Function(Pointer<Void>, Pointer<Uint8>, int);
typedef _Result = Pointer<Utf8> Function(Pointer<Void>);
typedef _LogC = Void Function(Int32);
typedef _Log = void Function(int);

class VoskError implements Exception {
  const VoskError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Tanınan metin; [isFinal] false ise cümle henüz bitmedi.
typedef Heard = ({String text, bool isFinal});

class VoskRecognizer {
  VoskRecognizer._(this._accept, this._result, this._partial, this._freeRec,
      this._freeModel, this._model, this._recognizer);

  final _Accept _accept;
  final _Result _result, _partial;
  final _Free _freeRec, _freeModel;
  final Pointer<Void> _model, _recognizer;
  Pointer<Uint8> _buffer = nullptr;
  int _capacity = 0;
  bool _closed = false;

  static VoskRecognizer open(String library, String modelDir,
      {int sampleRate = 16000}) {
    final DynamicLibrary lib;
    try {
      lib = DynamicLibrary.open(library);
    } catch (e) {
      throw VoskError('Dinleme kitaplığı yüklenemedi: $e');
    }
    lib.lookupFunction<_LogC, _Log>('vosk_set_log_level')(-1);
    final path = modelDir.toNativeUtf8();
    final model =
        lib.lookupFunction<_NewModel, _NewModel>('vosk_model_new')(path);
    calloc.free(path);
    if (model == nullptr) {
      throw const VoskError('Dinleme modeli yüklenemedi.');
    }
    final recognizer = lib.lookupFunction<_NewRecC, _NewRec>(
        'vosk_recognizer_new')(model, sampleRate.toDouble());
    final freeModel = lib.lookupFunction<_FreeC, _Free>('vosk_model_free');
    if (recognizer == nullptr) {
      freeModel(model);
      throw const VoskError('Dinleme başlatılamadı.');
    }
    return VoskRecognizer._(
        lib.lookupFunction<_AcceptC, _Accept>('vosk_recognizer_accept_waveform'),
        lib.lookupFunction<_Result, _Result>('vosk_recognizer_result'),
        lib.lookupFunction<_Result, _Result>('vosk_recognizer_partial_result'),
        lib.lookupFunction<_FreeC, _Free>('vosk_recognizer_free'),
        freeModel,
        model,
        recognizer);
  }

  /// 16 bit, tek kanallı ham sesi işler.
  Heard accept(Uint8List pcm) {
    if (pcm.length > _capacity) {
      if (_capacity > 0) calloc.free(_buffer);
      _capacity = pcm.length;
      _buffer = calloc<Uint8>(_capacity);
    }
    _buffer.asTypedList(pcm.length).setAll(0, pcm);
    final done = _accept(_recognizer, _buffer, pcm.length) == 1;
    final json = jsonDecode(
            (done ? _result : _partial)(_recognizer).toDartString())
        as Map<String, dynamic>;
    return (
      text: '${json[done ? 'text' : 'partial'] ?? ''}',
      isFinal: done
    );
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _freeRec(_recognizer);
    _freeModel(_model);
    if (_capacity > 0) calloc.free(_buffer);
  }
}
