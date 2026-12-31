import 'package:mami_core/mami_core.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError('FAIL: $name');
  print('ok $name');
}

void main() {
  check(fixTurkish('kamerayı ac') == 'kamerayı aç', 'ac');
  check(fixTurkish('muziği kapat') == 'müziği kapat', 'müzik');
  check(fixTurkish('anemi ara') == 'annemi ara', 'annemi');
  check(stripPhonePrefix('telefonda whatsapp aç') == 'whatsapp aç', 'telefon');
  check(stripPhonePrefix('telefon kamerasına geç') == null, 'kamera');
  check(isUnlockRequest('bilgisayarın kilit ekranını aç'), 'kilit ekranı');
  check(isUnlockRequest('kilidi aç'), 'kilidi');
  check(!isUnlockRequest('kilit nasıl açılır'), 'soru');
  check(isLockRequest('bilgisayarı kilitle'), 'kilitle');
  final d = WakeDetector()..aliases = ['ev ami'];
  check(d.feed('ev ami saat kaç')?.command == 'saat kaç', 'öğretilen');
  d.reset();
  check(d.feed('hey mani saat kaç')?.command == 'saat kaç', 'benzer');
  d.reset();
  check(d.feed('bugün hava güzel') == null, 'sıradan söz');
}
