import 'dart:io';

import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  // 28 Aralık 2026 Pazartesi.
  final now = DateTime(2026, 12, 28, 12);
  void check(String said, ActionType type, String value) {
    final c = parseCommand(said, now);
    expect(c, isA<DeviceCommand>(), reason: said);
    final a = (c as DeviceCommand).action;
    expect((a.type, a.value), (type, value), reason: said);
  }

  test('arama', () {
    check('annemi ara', ActionType.dial, 'annem|annemi');
    check("Ali'yi ara", ActionType.dial, 'Ali');
    check('Ahmet Yılmazı arar mısın', ActionType.dial,
        'Ahmet Yılmaz|Ahmet Yılmazı');
    check('0532 123 45 67 ara', ActionType.dial, '0532 123 45 67');
  });

  test('mesajlar', () {
    check("anneme whatsapp'tan geliyorum yaz", ActionType.whatsapp,
        'annem|anneme\ngeliyorum');
    check('anneme whatsapptan Akşama geç kalacağım gönder', ActionType.whatsapp,
        'annem|anneme\nAkşama geç kalacağım');
    check('whatsapptan babama yoldayım yaz', ActionType.whatsapp,
        'babam|babama\nyoldayım');
    check("Ali'ye sms gönder: toplantı başladı", ActionType.sms,
        'Ali\ntoplantı başladı');
    check('anneme mesaj at', ActionType.sms, 'annem|anneme\n');
  });

  test('müzik', () {
    check('müziği durdur', ActionType.media, 'pause');
    check('müziğe devam et', ActionType.media, 'play');
    check('sonraki şarkı', ActionType.media, 'next');
    check('önceki şarkıya dön', ActionType.media, 'previous');
  });

  test('zamanlayıcı', () {
    check('5 dakika say', ActionType.timer, '300');
    check('on beş dakikalık zamanlayıcı kur', ActionType.timer, '900');
    check('yarım saat say', ActionType.timer, '1800');
    check('zamanlayıcı kur 30 saniye', ActionType.timer, '30');
  });

  test('alarm', () {
    check("saat 7'ye alarm kur", ActionType.setAlarm, '07:00');
    check('07:30 alarm kur', ActionType.setAlarm, '07:30');
    check('saat yediye alarm kur', ActionType.setAlarm, '07:00');
    check('saat altıya alarm kur', ActionType.setAlarm, '06:00');
  });

  test('beni tanı ve hey mama', () {
    expect((parseCommand('Benim adım muhammed', now) as SetNameCommand).name,
        'Muhammed');
    expect((parseCommand('adım ne', now) as AboutMeCommand).nameOnly, isTrue);
    expect(parseCommand('beni tanıyor musun', now), isA<AboutMeCommand>());
    expect((parseCommand('bunu unutma: anahtarım çekmecede', now)
            as RememberCommand)
        .text, 'anahtarım çekmecede');
    expect(WakeDetector().feed('hey mama saat kaç')!.command, 'saat kaç');
    expect(WakeDetector().feed('mama nerede'), isNull);
  });

  test('geliştirici sorusu', () {
    for (final s in [
      'Seni kim yaptı?',
      'Mami seni kim geliştirdi',
      'geliştiricin kim',
      'sen kim tarafından yapıldın',
      'bu uygulamayı kim yaptı',
    ]) {
      expect(parseCommand(s, now), isA<DeveloperCommand>(), reason: s);
    }
    expect(parseCommand('telefonu kim yaptı', now), isNull);
  });

  test('takvim', () {
    String at(DateTime d) => d.toIso8601String();
    check('takvime cuma saat üçte dişçi ekle', ActionType.calendar,
        'dişçi\n${at(DateTime(2027, 1, 1, 15))}');
    check("yarın 10'da Toplantı ekle", ActionType.calendar,
        'Toplantı\n${at(DateTime(2026, 12, 29, 10))}');
    check('takvime pazartesi 09:30 spor ekle', ActionType.calendar,
        'spor\n${at(DateTime(2027, 1, 4, 9, 30))}');
    expect(googleCalendarUrl('dişçi\n2027-01-01T15:00:00.000')!.query,
        contains('dates=20270101T150000%2F20270101T160000'));
  });

  test('yol tarifi ve dosya', () {
    check("Taksim'e yol tarifi ver", ActionType.navigate, 'Taksim');
    check('Ankara Kalesi için navigasyon başlat', ActionType.navigate,
        'Ankara Kalesi');
    check('Bütçe dosyasını aç', ActionType.openFile, 'Bütçe');
    check('dosyayı aç', ActionType.openFile, '');
  });

  test('telefondan bilgisayara', () {
    expect(routeToPc('bilgisayarda rapor dosyasını aç', const []),
        'rapor dosyasını aç');
    expect(routeToPc('rapor dosyasını bilgisayarda aç', const []),
        'rapor dosyasını aç');
    expect(routeToPc('bilgisayardaki rapor dosyasını aç', const []),
        'rapor dosyasını aç');
    final c = parseCommand('bilgisayarda müziği durdur', now);
    expect((c as RemoteCommand).action.type, ActionType.media);
  });

  test('sorular ve yazı istekleri komut sayılmaz', () {
    for (final s in [
      'internette ara',
      'bunu ara',
      'kısa bir ara',
      'bana bir mesaj yaz',
      'müdüre izin mesajı yaz',
      'anneme güzel bir mesaj yaz',
      'WhatsApp nedir',
      'devam et',
      'yarın hava nasıl olacak',
      'listeye süt ekle',
      'beş dakikada makarna nasıl yapılır',
    ]) {
      expect(parseCommand(s, now), isNull, reason: s);
    }
  });

  test('dosya arama: tam ad önce, programlar açılmaz', () async {
    final root = await Directory.systemTemp.createTemp('mami');
    addTearDown(() => root.delete(recursive: true));
    for (final f in [
      'Belgeler/Rapor.pdf',
      'Belgeler/eski/rapor-2025.docx',
      'Belgeler/rapor.sh',
      'Belgeler/.gizli/rapor.txt',
    ]) {
      await File('${root.path}/$f').create(recursive: true);
    }
    final folders = userFolders(root.path);
    Future<List<String>> find(String n) async => [
          for (final f in await findFiles(n, folders)) f.uri.pathSegments.last
        ];
    expect(await find('rapor'), ['Rapor.pdf']);
    expect(await find('rapor 2025'), ['rapor-2025.docx']);
    expect(await find('yok'), isEmpty);
  });
}
