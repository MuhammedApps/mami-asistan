import 'dart:async';

import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

class _Fake implements Speaker {
  Completer<void>? playing;
  @override
  Future<void> speak(String text) => (playing = Completer<void>()).future;
  @override
  Future<void> stop() async {}
}

void main() {
  const said = 'Belirli biri hakkında bilgi mi istemiştiniz, yoksa en '
      'zenginler listesini mi merak ettiniz?';

  test('kendi cümlesinin yankısı tanınır', () async {
    final fake = _Fake();
    final guard = EchoGuard(fake);
    final done = guard.speak(said);
    expect(guard.speaking, isTrue);
    fake.playing!.complete();
    await done;
    expect(guard.speaking, isFalse);
    expect(guard.isEcho('biri misin yoksa etsinler listesi mi vereceksiniz'),
        isTrue);
    expect(guard.isEcho('yarın sabah sekizde beni uyandır lütfen'), isFalse);
    expect(guard.isEcho('evet'), isFalse);
  });

  test('durdurunca konuşuyor sayılmaz', () async {
    var now = DateTime(2027);
    final guard = EchoGuard(_Fake(), clock: () => now);
    unawaited(guard.speak(said));
    await guard.stop();
    expect(guard.speaking, isFalse);
    expect(guard.spokeWithin(const Duration(seconds: 1)), isTrue);
    now = now.add(const Duration(seconds: 2));
    expect(guard.spokeWithin(const Duration(seconds: 1)), isFalse);
  });
}
