import 'platform.dart';
import 'turkish.dart';

/// Telefon işleri için Türkçe cümleler: zamanlayıcı, müzik, takvim, mesaj,
/// arama, yol tarifi ve dosya açma. Tanınmazsa null (cümle modele gider).
/// Sesle dinlemede kesme işareti gelmez, sayılar sözcük olarak gelir.
DeviceAction? parsePhoneAction(String input, DateTime now) {
  final text = input
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[?.!]+$'), '');
  // trLower uzunluğu korur: eşleşme konumları özgün metinde de geçerlidir.
  final low = trLower(text);
  return _timer(low) ??
      _alarm(low) ??
      _media(low) ??
      _calendar(text, low, now) ??
      _message(text, low) ??
      _call(text, low) ??
      _navigate(text, low) ??
      _file(text, low);
}

const _units = {
  'sıfır': 0, 'bir': 1, 'iki': 2, 'üç': 3, 'dört': 4, 'beş': 5, 'altı': 6,
  'yedi': 7, 'sekiz': 8, 'dokuz': 9, //
};
const _tens = {
  'on': 10, 'yirmi': 20, 'otuz': 30, 'kırk': 40, 'elli': 50, 'altmış': 60,
  'yetmiş': 70, 'seksen': 80, 'doksan': 90, //
};

/// "15" ya da "on beş" → 15; sayı değilse null.
int? trNumber(String words) {
  final w = words.trim();
  if (RegExp(r'^\d{1,5}$').hasMatch(w)) return int.parse(w);
  final parts = w.split(' ');
  if (parts.length == 1) return _units[w] ?? _tens[w];
  if (parts.length == 2) {
    final ten = _tens[parts[0]], unit = _units[parts[1]];
    if (ten != null && unit != null && unit > 0) return ten + unit;
  }
  return null;
}

DeviceAction? _timer(String low) {
  const unit = r'(saniye|dakika|saat)(?:lik|lık)?';
  final m = RegExp('^(.+?) $unit '
              r'(?:geri say(?:ım)?(?: başlat| kur)?|say|tut|'
              r'(?:zamanlayıcı|sayaç)(?: kur| başlat| ayarla| aç)?)$')
          .firstMatch(low) ??
      RegExp('^(?:zamanlayıcı|sayaç)(?:yı)?(?: kur| başlat)? (.+?) $unit\$')
          .firstMatch(low);
  if (m == null) return null;
  final scale = switch (m[2]) { 'saat' => 3600, 'dakika' => 60, _ => 1 };
  final n = trNumber(m[1]!);
  final seconds = m[1] == 'yarım' ? scale ~/ 2 : (n == null ? 0 : n * scale);
  if (seconds < 1 || seconds > 86400) return null;
  return DeviceAction(ActionType.timer, '$seconds');
}

/// "saat 7'ye alarm kur", "07:30 alarmı kur", "saat yediye alarm kur".
DeviceAction? _alarm(String low) {
  final m = RegExp(r'^(?:(?:bana|yarın) )?(?:saat )?(.+?) (?:için )?alarm(?:ı)? kur$')
      .firstMatch(low);
  if (m == null) return null;
  final said = m[1]!.replaceFirst(RegExp(r"['’]?(ya|ye|a|e)$"), '');
  final clock = RegExp(r'^(\d{1,2})(?:[:. ](\d{2}))?$').firstMatch(said);
  final hour = clock != null
      ? int.parse(clock[1]!)
      : trNumber(said) ?? trNumber(m[1]!);
  final minute = int.parse(clock?[2] ?? '0');
  if (hour == null || hour > 23 || minute > 59) return null;
  return DeviceAction(ActionType.setAlarm, '${two(hour)}:${two(minute)}');
}

final _mediaPatterns = {
  'pause': RegExp(r'^((müziği|şarkıyı|videoyu) (durdur|duraklat|kapat)|durdur)$'),
  'play': RegExp(r'^((müziği|şarkıyı|videoyu) (devam ettir|başlat|oynat|aç)'
      r'|(müzik|şarkı) (aç|çal|başlat)|(müziğe|şarkıya|videoya) devam( et)?)$'),
  'next': RegExp(r'^((sonraki|sıradaki) (şarkı|parça|video)(ya)?( geç| aç)?'
      r'|şarkıyı (geç|değiştir))$'),
  'previous':
      RegExp(r'^önceki (şarkı|parça|video)(ya)?( geç| dön| aç)?$'),
};

DeviceAction? _media(String low) {
  for (final e in _mediaPatterns.entries) {
    if (e.value.hasMatch(low)) return DeviceAction(ActionType.media, e.key);
  }
  return null;
}

const _weekdays = [
  'pazartesi', 'salı', 'çarşamba', 'perşembe', 'cuma', 'cumartesi', 'pazar', //
];

/// "takvime cuma saat üçte dişçi ekle", "yarın 15:30 toplantı ekle".
DeviceAction? _calendar(String text, String low, DateTime now) {
  if (!low.endsWith(' ekle')) return null;
  var body = low.substring(0, low.length - 5);
  var original = text.substring(0, body.length);

  void cut(int start, int end) {
    body = body.replaceRange(start, end, ' ' * (end - start));
    original = original.replaceRange(start, end, ' ' * (end - start));
  }

  final keyword = RegExp(r'(^| )(takvime|takvimime)(?= |$)').firstMatch(body);
  if (keyword != null) cut(keyword.start, keyword.end);

  int? weekday;
  int? offset;
  final day = RegExp('(^| )(bugün|yarın|${_weekdays.join('|')})'
          r'( günü)?(?= |$)')
      .firstMatch(body);
  if (day != null) {
    final name = day[2]!;
    if (name == 'bugün') {
      offset = 0;
    } else if (name == 'yarın') {
      offset = 1;
    } else {
      weekday = _weekdays.indexOf(name) + 1;
    }
    cut(day.start, day.end);
  }

  int? hour;
  var minute = 0;
  final clock = RegExp(r"(^| )(saat )?(\d{1,2})[:.](\d{2})(['’]?[dt][ea])?(?= |$)")
      .firstMatch(body);
  if (clock != null) {
    hour = int.parse(clock[3]!);
    minute = int.parse(clock[4]!);
    cut(clock.start, clock.end);
  } else {
    // "saat üçte", "3'te", "on birde"; "saat" yoksa ek zorunlu.
    final number = '(?:(?:${_tens.keys.join('|')}) )?'
        '(?:${[..._units.keys, ..._tens.keys].join('|')})|\\d{1,2}';
    final m = RegExp('(^| )(saat )?($number)'
            r"(['’]?(?:de|da|te|ta))?(?= |$)")
        .allMatches(body)
        .where((m) => m[2] != null || m[4] != null)
        .firstOrNull;
    if (m != null) {
      hour = trNumber(m[3]!);
      // Konuşma dilinde "saat üçte" öğleden sonradır.
      if (hour != null && hour >= 1 && hour <= 7) hour += 12;
      cut(m.start, m.end);
    }
  }
  // "takvime" denmediyse gün ve saat birlikte gerekir.
  if (keyword == null && (hour == null || day == null)) return null;
  if (keyword != null && hour == null && day == null) return null;
  if ((hour ?? 0) > 23 || minute > 59) return null;

  var at = DateTime(now.year, now.month, now.day, hour ?? 9, minute);
  if (weekday != null) {
    var add = (weekday - now.weekday) % 7;
    if (add == 0 && !at.isAfter(now)) add = 7;
    at = DateTime(at.year, at.month, at.day + add, at.hour, at.minute);
  } else if (offset != null) {
    at = DateTime(at.year, at.month, at.day + offset, at.hour, at.minute);
  } else if (!at.isAfter(now)) {
    at = DateTime(at.year, at.month, at.day + 1, at.hour, at.minute);
  }
  final title = original.replaceAll(RegExp(r'\s+'), ' ').trim();
  return DeviceAction(ActionType.calendar,
      '${title.isEmpty ? 'Randevu' : title}\n${at.toIso8601String()}');
}

/// Rehberde aranacak aday adlar: önce eki atılmış hâli, sonra söylendiği gibi.
/// "annemi" → "annem|annemi", "Ali'ye" → "Ali".
String _names(String spoken, RegExp suffix) {
  final apostrophe = spoken.indexOf(RegExp("['’]"));
  if (apostrophe > 0) return spoken.substring(0, apostrophe);
  final m = suffix.firstMatch(trLower(spoken));
  if (m == null || m.start < 2) return spoken;
  return '${spoken.substring(0, m.start)}|$spoken';
}

final _dative = RegExp(r'(ya|ye|a|e)$');
final _accusative = RegExp(r'(yı|yi|yu|yü|ı|i|u|ü)$');

/// Bunlarla başlayan cümleler mesaj isteği değil, yazı yazdırmadır.
const _notNames = {'bana', 'bir', 'bunu', 'şunu', 'onu', 'güzel'};

bool _isName(String s) {
  final words = trLower(s).split(' ');
  return words.length <= 3 && !words.any(_notNames.contains);
}

DeviceAction? _message(String text, String low) {
  const app = r"(whatsapp|vatsap|watsap|sms|mesaj)(?:['’]?(?:tan|dan|ta|da|a))?"
      r'(?: olarak| ile)?';
  const verb = r'(?:yaz|gönder|at)';
  RegExpMatch? m;
  String who, body;
  int group(String s) => low.indexOf(s);
  if ((m = RegExp('^(.+?) $app $verb(?:[:,]? (.+))?\$').firstMatch(low)) !=
      null) {
    who = text.substring(0, m![1]!.length);
    body = m[3] == null ? '' : text.substring(text.length - m[3]!.length);
  } else if ((m = RegExp('^(.+?) $app (.+) $verb\$').firstMatch(low)) != null) {
    who = text.substring(0, m![1]!.length);
    final start = group(m[3]!);
    body = text.substring(start, start + m[3]!.length);
  } else if ((m = RegExp('^$app (\\S+) (.+) $verb\$').firstMatch(low)) != null) {
    final nameStart = group(' ${m![2]!} ') + 1;
    who = text.substring(nameStart, nameStart + m[2]!.length);
    final start = nameStart + m[2]!.length + 1;
    body = text.substring(start, start + m[3]!.length);
  } else {
    return null;
  }
  if (!_isName(who)) return null;
  final kind = m[0]!.contains(RegExp('whatsapp|vatsap|watsap'))
      ? ActionType.whatsapp
      : ActionType.sms;
  return DeviceAction(kind, '${_names(who, _dative)}\n$body');
}

DeviceAction? _call(String text, String low) {
  final m = RegExp(r'^(.+?) (telefonla )?(ara|arar mısın|arayın)$')
      .firstMatch(low);
  if (m == null) return null;
  final spoken = text.substring(0, m[1]!.length);
  final words = m[1]!.split(' ');
  if (!_isName(spoken) && !RegExp(r'^\+?[\d ()-]+$').hasMatch(spoken)) {
    return null;
  }
  // "internette ara" gibi araştırma istekleri arama değildir.
  if (words.any((w) => RegExp(
          r'^(internet|google|web|youtube|vikipedi|wikipedia|haber|dosya|hakkında)')
      .hasMatch(w))) {
    return null;
  }
  final number = RegExp(r'^\+?[\d ()-]{3,}$').hasMatch(spoken);
  // Belirtme eki yoksa ("kısa bir ara") arama sayılmaz.
  if (!number &&
      m[2] == null &&
      !_accusative.hasMatch(words.last) &&
      !words.last.contains(RegExp("['’]"))) {
    return null;
  }
  return DeviceAction(
      ActionType.dial, number ? spoken : _names(spoken, _accusative));
}

DeviceAction? _navigate(String text, String low) {
  final m = RegExp(r'^(.+?) (?:için )?(?:yol tarifi(?: ver| al| aç| göster)?'
          r'|navigasyon(?: başlat| aç)?)$')
      .firstMatch(low);
  if (m == null) return null;
  final place = text
      .substring(0, m[1]!.length)
      .replaceFirst(RegExp(r"['’](ya|ye|a|e|na|ne)$"), '');
  return DeviceAction(ActionType.navigate, place);
}

DeviceAction? _file(String text, String low) {
  final m = RegExp(r'^(?:(.+?) )?(?:dosyasını|dosyayı|belgesini|belgeyi) aç$')
      .firstMatch(low);
  if (m == null) return null;
  return DeviceAction(
      ActionType.openFile, m[1] == null ? '' : text.substring(0, m[1]!.length));
}
