import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 25, 23, 30);
  T parse<T>(String s) => parseCommand(s, now) as T;

  test('saat ve tarih', () {
    expect(parseCommand('Saat kaç?', now), isA<TimeCommand>());
    expect(parseCommand('Bugün günlerden ne?', now), isA<DateCommand>());
    expect(trDate(now), '25 Aralık 2026 Cuma');
  });

  test('görev, not ve hafıza özgün yazımı korur', () {
    expect(parse<AddTaskCommand>('Görev ekle: İzmir Raporu').title, 'İzmir Raporu');
    expect(parse<RememberCommand>('NOT AL: Süt al').isNote, isTrue);
    final r = parse<RememberCommand>('Bunu hatırla: Kahveyi sade içerim');
    expect(r.text, 'Kahveyi sade içerim');
    expect(r.isNote, isFalse);
    expect(parseCommand('görevlerim', now), isA<ListTasksCommand>());
  });

  test('göreli hatırlatıcı', () {
    final r = parse<AddReminderCommand>('10 dakika sonra çayı hatırlat');
    expect(r.at, now.add(const Duration(minutes: 10)));
    expect(r.text, 'çayı');
  });

  test('saatli hatırlatıcı; geçmiş saat ertesi güne', () {
    final r = parse<AddReminderCommand>("18:00'de toplantıyı hatırlat");
    expect(r.at, DateTime(2026, 12, 26, 18));
    expect(r.text, 'toplantıyı');
    final t = parse<AddReminderCommand>('yarın 09:00 Rapor gönder hatırlat');
    expect(t.at, DateTime(2026, 12, 26, 9));
    expect(t.text, 'Rapor gönder');
    final s = parse<AddReminderCommand>("yarın saat 9'da ilaç hatırlat");
    expect(s.at, DateTime(2026, 12, 26, 9));
    expect(s.text, 'ilaç');
  });

  test('belirsiz veya hatalı hatırlatıcı modele bırakılır', () {
    expect(parseCommand('annemi aramayı hatırlat', now), isNull);
    expect(parseCommand("25:99'da x hatırlat", now), isNull);
    expect(parseCommand('bugün 08:00 x hatırlat', now), isNull);
  });

  test('hesap makinesi', () {
    expect(parse<CalculateCommand>('12*(3+4) kaç').result, 84);
    expect(parse<CalculateCommand>('hesapla 2,5 x 4').result, 10);
    expect(evaluate('1/0'), isNull);
    expect(evaluate('2+'), isNull);
    expect(evaluate('(' * 500), isNull);
    expect(formatNumber(10 / 4), '2,5');
    expect(parseCommand('2026', now), isNull);
  });

  test('cihaz komutları', () {
    expect(parse<DeviceCommand>('sesi %50 yap').action.value, '50');
    expect(parse<DeviceCommand>('feneri aç').action.value, 'on');
    expect(parse<DeviceCommand>('youtube.com aç').action.value, 'https://youtube.com');
    final app = parse<DeviceCommand>('Spotify uygulamasını aç').action;
    expect(app.type, ActionType.openApp);
    expect(app.value, 'Spotify');
  });

  test('normal sorular komut sayılmaz', () {
    for (final s in ['Yapay zeka nedir?', 'Merhaba dünya programı yaz', 'Bana bir şiir yaz']) {
      expect(parseCommand(s, now), isNull, reason: s);
    }
  });
}
