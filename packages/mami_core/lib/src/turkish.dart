/// Türkçe İ/I kurallarına uyan küçük harfe çevirme. Uzunluk korunur.
String trLower(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

/// "muhammed ali" → "Muhammed Ali" (i → İ).
String capitalizeName(String name) => [
      for (final w in name.trim().split(' '))
        if (w.isNotEmpty)
          '${w[0] == 'i' ? 'İ' : w[0] == 'ı' ? 'I' : w[0].toUpperCase()}'
              '${w.substring(1)}'
    ].join(' ');

const trMonths = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', //
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];
const trDays = [
  'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar', //
];

String two(int n) => n.toString().padLeft(2, '0');
String trTime(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
String trDate(DateTime t) =>
    '${t.day} ${trMonths[t.month - 1]} ${t.year} ${trDays[t.weekday - 1]}';

/// "Bugün 18:00", "Yarın 09:00" veya "3 Ocak 10:00".
String trWhen(DateTime at, DateTime now) {
  final days = DateTime.utc(at.year, at.month, at.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
  final day = switch (days) {
    0 => 'Bugün',
    1 => 'Yarın',
    _ => '${at.day} ${trMonths[at.month - 1]}',
  };
  return '$day ${trTime(at)}';
}
