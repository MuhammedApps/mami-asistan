import 'platform.dart';
import 'voice_commands.dart';

/// Konuşucuyu sarar: MAMI konuşurken ve hemen sonrasında mikrofon açılmasın,
/// yine de duyduğu kendi cümlesi kullanıcının sözü sanılmasın.
class EchoGuard implements Speaker {
  EchoGuard(this.inner, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;
  final Speaker inner;
  final DateTime Function() _now;

  int _active = 0;
  int _generation = 0;
  DateTime _ended = DateTime(2000);
  String _said = '';

  bool get speaking => _active > 0;

  /// Son [within] içinde konuştu mu (ya da hâlâ konuşuyor mu)?
  bool spokeWithin(Duration within) =>
      speaking || _now().difference(_ended) < within;

  @override
  Future<void> speak(String text) async {
    final generation = _generation;
    _active++;
    final all = '$_said ${normalizeSpeech(text)}'.trim();
    _said = all.length > 1500 ? all.substring(all.length - 1500) : all;
    try {
      await inner.speak(text);
    } finally {
      if (generation == _generation) {
        _active--;
        _ended = _now();
      }
    }
  }

  @override
  Future<void> stop() {
    _generation++;
    if (_active > 0) _ended = _now();
    _active = 0;
    return inner.stop();
  }

  /// Konuşma bitip hoparlörün yankısı sönene kadar bekler.
  Future<void> settle(
      {Duration quiet = const Duration(milliseconds: 700)}) async {
    while (spokeWithin(quiet)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Duyulan cümlenin sözcüklerinin çoğu az önce söylenenlerde (yaklaşık
  /// olarak) geçiyorsa true. Kısa cevaplar ("evet", "saat kaç") hiç atılmaz.
  bool isEcho(String heard) {
    final words = normalizeSpeech(heard).split(' ');
    if (words.length < 4 || _said.isEmpty) return false;
    final said = _said.split(' ').toSet();
    bool near(String w) =>
        said.contains(w) ||
        (w.length >= 4 &&
            said.any((s) {
              final length = s.length > w.length ? s.length : w.length;
              return 1 - editDistance(w, s) / length >= 0.6;
            }));
    return words.where(near).length / words.length >= 0.7;
  }
}
