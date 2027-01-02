import 'phone_commands.dart';
import 'platform.dart';
import 'turkish.dart';
import 'voice_commands.dart';

/// İnternetsiz ve API kotası harcamadan çalışan Türkçe komutlar.
sealed class Command {
  const Command();
}

/// Selamlaşma gibi kalıplar modele gitmeden anında yanıtlanır.
class SmallTalkCommand extends Command {
  const SmallTalkCommand(this.answer);
  final String answer;
}

const _smallTalk = {
  r'(merhaba|selam|selamlar)( mami)?': 'Merhaba, size nasıl yardımcı olabilirim?',
  r'(mami )?nasılsın( mami)?': 'İyiyim, teşekkür ederim. Siz nasılsınız?',
  r'(sesim geliyor( mu)?|(beni|sesimi) duyuyor musun)': 'Evet, sizi duyuyorum.',
  r'(teşekkürler|teşekkür ederim|sağ ol|sağol)( mami)?': 'Rica ederim.',
};

class TimeCommand extends Command {
  const TimeCommand();
}

class DateCommand extends Command {
  const DateCommand();
}

class AddTaskCommand extends Command {
  const AddTaskCommand(this.title);
  final String title;
}

class ListTasksCommand extends Command {
  const ListTasksCommand();
}

class AddReminderCommand extends Command {
  const AddReminderCommand(this.text, this.at);
  final String text;
  final DateTime at;
}

class ListRemindersCommand extends Command {
  const ListRemindersCommand();
}

class RememberCommand extends Command {
  const RememberCommand(this.text, {this.isNote = false});
  final String text;
  final bool isNote;
}

/// "Seni kim yaptı?": geliştirici tanıtılır ve web sitesi açılır.
class DeveloperCommand extends Command {
  const DeveloperCommand();
}

const developerName = 'Muhammed Rama';
const developerSite = 'https://muhammedapps.github.io/muhammed-apps/';

final _developer = RegExp(r'^(?:mami )?(?:peki )?(?:'
    r'(?:seni|bu uygulamayı|bu programı) kim (?:yaptı|geliştirdi|yarattı|tasarladı|kodladı|üretti|yazdı)'
    r'|kim (?:yaptı|geliştirdi|yarattı|tasarladı|kodladı|üretti) seni'
    r'|sen(?:i)? kim(?:in)? tarafından (?:yapıldın|geliştirildin|yaratıldın|tasarlandın|kodlandın|üretildin)'
    r'|(?:senin )?(?:geliştiricin|yapımcın|yaratıcın|sahibin|yapanın) kim(?:dir)?'
    r')(?: mami)?$');

class WeatherCommand extends Command {
  const WeatherCommand(this.cities, {this.tomorrow = false});

  /// Boşsa kayıtlı şehir kullanılır.
  final List<String> cities;
  final bool tomorrow;
}

class SetCityCommand extends Command {
  const SetCityCommand(this.city);
  final String city;
}

WeatherCommand? _weather(String text, String low) {
  var body = low;
  var original = text.substring(0, low.length);
  var tomorrow = false;
  final day = RegExp(r'(^| )(bugün|yarın)(?= |$)').firstMatch(body);
  if (day != null) {
    tomorrow = day[2] == 'yarın';
    body = body.replaceRange(day.start, day.end, '').trim();
    original = original.replaceRange(day.start, day.end, '').trim();
  }
  final m = RegExp(r'^(?:(.+?) )??(?:hava(?: durumu)?(?: nasıl(?: olacak| olur)?| ne| söyle| kaç derece)?'
          r'|yağmur yağacak mı)$')
      .firstMatch(body);
  // Tek başına "hava" bir soru değildir.
  if (m == null || body == 'hava') return null;
  final said = m[1];
  if (said == null) return WeatherCommand(const [], tomorrow: tomorrow);
  if (said.split(' ').length > 3 || said == 'dışarıda') {
    return said == 'dışarıda'
        ? WeatherCommand(const [], tomorrow: tomorrow)
        : null;
  }
  final spoken = original.substring(0, said.length);
  return WeatherCommand(placeNames(spoken), tomorrow: tomorrow);
}

/// "Ankara'da" → "Ankara"; kesme işareti yoksa "ankarada" → önce "ankara".
List<String> placeNames(String spoken) {
  final apostrophe = spoken.indexOf(RegExp("['’]"));
  if (apostrophe > 0) return [spoken.substring(0, apostrophe)];
  final m = RegExp(r'(da|de|ta|te)$').firstMatch(trLower(spoken));
  if (m == null || m.start < 3) return [spoken];
  return [spoken.substring(0, m.start), spoken];
}

class MailCommand extends Command {
  const MailCommand();
}

class PrintCommand extends Command {
  const PrintCommand();
}

class ReadNotificationsCommand extends Command {
  const ReadNotificationsCommand({this.messagesOnly = false});
  final bool messagesOnly;
}

class BriefingCommand extends Command {
  const BriefingCommand();
}

final _notifications = RegExp(r'^(?:(?:gelen|yeni|son) )?'
    r'(bildirim|mesaj)(?:ler|lar)(?:imi|ımı|im|ım|i|ı)? (?:oku|göster|neler|var mı)$');
final _mail = RegExp(r'^(?:(?:yeni|son) )?(?:mail|e-?posta)'
    r'(?:ler)?(?:imi|im|i)? (?:oku|özetle|kontrol et|var mı)$|^mail özeti$');
final _print = RegExp(r'^(?:bunu |son cevabı |son yanıtı |sohbeti )?'
    r'(?:yazdır|yazıcıdan çıkar|yazıcıya gönder)$');
final _briefing = RegExp(r'^(?:günaydın(?: mami)?|(?:günlük|sabah) özet(?:i|im|imi)?'
    r'|bugünün özeti|bugünü özetle|günümü özetle|(?:bana )?(?:bir )?özet (?:geç|ver))$');

class SetNameCommand extends Command {
  const SetNameCommand(this.name);
  final String name;
}

class AboutMeCommand extends Command {
  const AboutMeCommand({this.nameOnly = false});
  final bool nameOnly;
}

class CalculateCommand extends Command {
  const CalculateCommand(this.expression, this.result);
  final String expression;
  final double result;
}

class DeviceCommand extends Command {
  const DeviceCommand(this.action);
  final DeviceAction action;
}

/// "bilgisayarda youtube.com aç": eşleşmiş bilgisayara gönderilir.
class RemoteCommand extends Command {
  const RemoteCommand(this.action);
  final DeviceAction action;
}

/// "Esenyurt kameralarını göster": Windy.com'daki halka açık kameralar.
class WebcamCommand extends Command {
  const WebcamCommand(this.place);
  final String place;
}

/// Tanınmazsa null döner (mesaj Gemini'ye gider).
Command? parseCommand(String input, DateTime now) {
  final text = input.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return null;
  final low = trLower(text).replaceAll(RegExp(r'[?.!]+$'), '').trim();

  if (_developer.hasMatch(low)) return const DeveloperCommand();
  final read = _notifications.firstMatch(low);
  if (read != null) {
    return ReadNotificationsCommand(messagesOnly: read[1] == 'mesaj');
  }
  if (_briefing.hasMatch(low)) return const BriefingCommand();
  if (_mail.hasMatch(low)) return const MailCommand();
  if (_print.hasMatch(low)) return const PrintCommand();
  final weather = _weather(text, low);
  if (weather != null) return weather;
  final city = RegExp(r"^(?:benim )?şehrim ([a-zçğıöşü]+)$").firstMatch(low);
  if (city != null && !const {'ne', 'neresi'}.contains(city[1])) {
    return SetCityCommand(
        capitalizeName(text.substring(city.end - city[1]!.length, city.end)));
  }

  for (final e in _smallTalk.entries) {
    if (RegExp('^(?:${e.key})\$').hasMatch(low)) {
      return SmallTalkCommand(e.value);
    }
  }
  if (RegExp(r'^(şu an )?saat (kaç|kaç oldu)$').hasMatch(low)) {
    return const TimeCommand();
  }
  if (RegExp(r'^(bugün )?(günlerden ne|tarih ne|bugünün tarihi( ne)?|ayın kaçı)$')
      .hasMatch(low)) {
    return const DateCommand();
  }
  if (RegExp(r'^(görevlerim|görevleri (göster|listele)|görev listesi)$')
      .hasMatch(low)) {
    return const ListTasksCommand();
  }
  if (RegExp(r'^(hatırlatıcılarım|hatırlatıcıları (göster|listele))$')
      .hasMatch(low)) {
    return const ListRemindersCommand();
  }

  final remote = stripPcPrefix(text);
  if (remote != null) {
    final inner = parseCommand(remote, now);
    return inner is DeviceCommand ? RemoteCommand(inner.action) : null;
  }

  // Aynı uzunlukta olduğu için eşleşme konumları özgün metinde geçerlidir.
  final lowFull = trLower(text);
  String? after(RegExp prefix) {
    final m = prefix.firstMatch(lowFull);
    if (m == null) return null;
    final rest = text.substring(m.end).trim();
    return rest.isEmpty ? null : rest;
  }

  var rest = after(RegExp(r'^(görev ekle|yeni görev)\s*[:,-]?\s+'));
  if (rest != null) return AddTaskCommand(rest);
  rest = after(RegExp(r'^(not al|not ekle)\s*[:,-]?\s+'));
  if (rest != null) return RememberCommand(rest, isNote: true);
  rest = after(RegExp(r'^(kameralar|kamera|canlı kamera(lar)?)\s*[:,-]?\s+'));
  if (rest != null) return WebcamCommand(rest);
  final webcam = RegExp(
          r'^(.{2,40}?) (?:canlı )?kameralar[ıi]n[ıi]\s*(göster|aç|bul)?$')
      .firstMatch(low);
  if (webcam != null) {
    return WebcamCommand(text.substring(0, webcam[1]!.length));
  }
  if (RegExp(r'^(benim )?(adım|ismim) (ne|neydi)$').hasMatch(low)) {
    return const AboutMeCommand(nameOnly: true);
  }
  if (RegExp(r'^(beni tanıyor musun|benim hakkımda ne(ler)? biliyorsun|'
          r'beni anlat|hakkımda ne(ler)? biliyorsun)$')
      .hasMatch(low)) {
    return const AboutMeCommand();
  }
  final name = RegExp(r'^(?:benim )?(?:adım|ismim) ([a-zçğıöşü]+(?: [a-zçğıöşü]+){0,2})$')
      .firstMatch(low);
  if (name != null && !const {'ne', 'neydi', 'nedir'}.contains(name[1])) {
    final said = text.substring(name.end - name[1]!.length, name.end);
    return SetNameCommand(capitalizeName(said));
  }
  rest = after(RegExp(
      r'^(bunu hatırla|bunu unutma|unutma ki|aklında tut|hafızana al)\s*[:,-]?\s+'));
  if (rest != null) return RememberCommand(rest);

  final reminder = _parseReminder(text, lowFull, now);
  if (reminder != null) return reminder;

  final phone = parsePhoneAction(text, now);
  if (phone != null) return DeviceCommand(phone);

  final volume =
      RegExp(r'^ses(i| düzeyini| seviyesini)? (yüzde |%)?(\d{1,3}) ?(yap|ayarla)$')
          .firstMatch(low);
  if (volume != null) {
    final v = int.parse(volume[3]!).clamp(0, 100);
    return DeviceCommand(DeviceAction(ActionType.setVolume, '$v'));
  }
  final torch = RegExp(r'^(el )?fener(i)? (aç|kapat)$').firstMatch(low);
  if (torch != null) {
    return DeviceCommand(
        DeviceAction(ActionType.torch, torch[3] == 'aç' ? 'on' : 'off'));
  }
  if (RegExp(r'^(sistem )?ayarları(nı)? aç$').hasMatch(low)) {
    return const DeviceCommand(DeviceAction(ActionType.openSettings, ''));
  }
  final url =
      RegExp(r'^((https?://)?[\w-]+(\.[\w-]+)+(/\S*)?) (adresini |sitesini )?aç$')
          .firstMatch(low);
  if (url != null) {
    var u = text.substring(0, url[1]!.length);
    if (!u.contains('://')) u = 'https://$u';
    return DeviceCommand(DeviceAction(ActionType.openUrl, u));
  }
  final app = RegExp(r'^(.{2,40}?) (uygulamasını )?aç$').firstMatch(low);
  if (app != null && app[1]!.split(' ').length <= 3) {
    return DeviceCommand(DeviceAction(
        ActionType.openApp, text.substring(0, app[1]!.length).trim()));
  }

  var expr = low.replaceFirst(RegExp(r'^hesapla\s*:?\s*'), '');
  expr = expr.replaceFirst(RegExp(r'\s*(kaç( eder)?|=)$'), '');
  if (RegExp(r'^[\d\s.,+\-*/x×÷()]+$').hasMatch(expr) &&
      RegExp(r'\d\s*[+\-*/x×÷]\s*[\d(]|\)\s*[+\-*/x×÷]').hasMatch(expr)) {
    final value = evaluate(expr);
    if (value != null) return CalculateCommand(expr, value);
  }
  return null;
}

/// "18:00'de toplantıyı hatırlat", "yarın 9:30 rapor hatırlat",
/// "10 dakika sonra çayı hatırlat".
AddReminderCommand? _parseReminder(String text, String low, DateTime now) {
  final verb = RegExp(r'\s*(bana )?(hatırlat(ır mısın)?)[.!?]*$').firstMatch(low);
  if (verb == null) return null;
  var body = low.substring(0, verb.start);
  var original = text.substring(0, verb.start);

  String cut(Match m) {
    original = original.replaceRange(m.start, m.end, ' ');
    return body = body.replaceRange(m.start, m.end, ' ');
  }

  DateTime? at;
  final rel =
      RegExp(r'(\d{1,4}) (saniye|dakika|dk|saat|gün) sonra').firstMatch(body);
  if (rel != null) {
    final n = int.parse(rel[1]!);
    at = now.add(switch (rel[2]) {
      'saniye' => Duration(seconds: n),
      'saat' => Duration(hours: n),
      'gün' => Duration(days: n),
      _ => Duration(minutes: n),
    });
    cut(rel);
  } else {
    var dayOffset = 0;
    final day = RegExp(r'(^|\s)(bugün|yarın)(\s|$)').firstMatch(body);
    if (day != null) {
      dayOffset = day[2] == 'yarın' ? 1 : 0;
      cut(day);
    }
    final clock = RegExp(
            r"(saat )?\b(\d{1,2})[:.](\d{2})(['’]?(de|da|te|ta|ye|ya|e|a))?(?=\s|$)")
        .firstMatch(body);
    final hourOnly = clock != null
        ? null
        : RegExp(r"saat (\d{1,2})(['’]?(de|da|te|ta|ye|ya|e|a))?(?=\s|$)")
            .firstMatch(body);
    if (clock == null && hourOnly == null) return null;
    final h = int.parse(clock?[2] ?? hourOnly![1]!);
    final min = int.parse(clock?[3] ?? '0');
    if (h > 23 || min > 59) return null;
    at = DateTime(now.year, now.month, now.day + dayOffset, h, min);
    if (!at.isAfter(now)) {
      if (day?[2] == 'bugün') return null; // Geçmiş saat: modele bırak.
      at = DateTime(now.year, now.month, now.day + 1, h, min);
    }
    cut((clock ?? hourOnly)!);
  }
  var what = original.replaceAll(RegExp(r'\s+'), ' ').trim();
  what = what.replaceFirst(RegExp(r'^(bana|beni)\s+', caseSensitive: false), '');
  return AddReminderCommand(what.isEmpty ? 'Hatırlatma' : what, at);
}

/// Basit aritmetik; geçersiz ifade veya sıfıra bölmede null.
double? evaluate(String source) {
  final s = source
      .replaceAll(RegExp(r'\s'), '')
      .replaceAll(RegExp('[x×]'), '*')
      .replaceAll('÷', '/')
      .replaceAll(',', '.');
  var i = 0;
  var depth = 0;

  bool eat(String c) {
    if (i < s.length && s[i] == c) {
      i++;
      return true;
    }
    return false;
  }

  late double Function() expression;
  double factor() {
    if (++depth > 60) throw const FormatException();
    try {
      if (eat('-')) return -factor();
      if (eat('+')) return factor();
      if (eat('(')) {
        final v = expression();
        if (!eat(')')) throw const FormatException();
        return v;
      }
      final m = RegExp(r'\d+(\.\d+)?').matchAsPrefix(s, i);
      if (m == null) throw const FormatException();
      i = m.end;
      return double.parse(m[0]!);
    } finally {
      depth--;
    }
  }

  double term() {
    var v = factor();
    while (true) {
      if (eat('*')) {
        v *= factor();
      } else if (eat('/')) {
        v /= factor();
      } else {
        return v;
      }
    }
  }

  expression = () {
    var v = term();
    while (true) {
      if (eat('+')) {
        v += term();
      } else if (eat('-')) {
        v -= term();
      } else {
        return v;
      }
    }
  };

  try {
    final v = expression();
    return i == s.length && v.isFinite ? v : null;
  } on FormatException {
    return null;
  }
}

String formatNumber(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.round().toString();
  return v
      .toStringAsFixed(6)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '')
      .replaceAll('.', ',');
}
