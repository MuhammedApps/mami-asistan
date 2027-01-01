/// Uyandırma sözcüğü ve sesle bilgisayara yönlendirme (saf Dart).
library;

import 'models.dart';
import 'turkish.dart';

const defaultWakeWord = 'hey mami';

/// Karşılaştırma için sadeleştirme: küçük harf, Türkçe harfler ASCII'ye,
/// noktalama yok.
String normalizeSpeech(String text) {
  const map = {'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u', 'â': 'a'};
  final out = StringBuffer();
  for (final c in trLower(text).split('')) {
    out.write(map[c] ?? c);
  }
  return out
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}

int editDistance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      var best = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      if (previous[j] + 1 < best) best = previous[j] + 1;
      if (current[j - 1] + 1 < best) best = current[j - 1] + 1;
      current[j] = best;
    }
    previous = current;
  }
  return previous[b.length];
}

/// Uyandırma sözcüğü duyuldu; [command] boşsa komut sonraki cümlede beklenir.
class WakeResult {
  const WakeResult(this.command);
  final String command;
}

/// Sürekli dinlemeden gelen cümleleri süzer. Uyandırma sözcüğü olmayan
/// konuşmalar hiçbir yere gönderilmez.
class WakeDetector {
  WakeDetector({this.word = defaultWakeWord, DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  String word;

  /// Kullanıcının sesiyle öğretilen biçimler: tanıyıcı "hey mami"yi nasıl
  /// duyuyorsa.
  List<String> aliases = const [];
  final DateTime Function() _now;
  static const window = Duration(seconds: 8);
  DateTime? _armedUntil;

  bool get armed => _armedUntil != null && _now().isBefore(_armedUntil!);

  void reset() => _armedUntil = null;

  /// Komut bekleme süresini yeniden başlatır ("Efendim" dedikten sonra).
  void arm() => _armedUntil = _now().add(window);

  WakeResult? feed(String utterance) {
    final spoken = utterance.trim().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (spoken.isEmpty) return null;
    final end = _wakeEnd([for (final w in spoken) normalizeSpeech(w)]);
    if (end != null) {
      final rest = spoken.sublist(end).join(' ');
      if (rest.isEmpty) {
        arm();
      } else {
        reset();
      }
      return WakeResult(rest);
    }
    if (!armed) return null;
    reset();
    return WakeResult(spoken.join(' '));
  }

  /// Uyandırma sözcüğünden sonraki ilk kelimenin sırası; yoksa null.
  int? _wakeEnd(List<String> tokens) {
    final wake = normalizeSpeech(word).split(' ');
    if (wake.first.isEmpty) return null;
    bool near(String heard, String wanted) =>
        heard == wanted ||
        (wanted.length >= 4 && editDistance(heard, wanted) <= 1) ||
        // "hey" tanıyıcıda sık sık "ey" veya "he" olarak çıkar.
        (wanted == 'hey' && (heard == 'ey' || heard == 'he'));
    for (final alias in aliases) {
      final a = normalizeSpeech(alias).split(' ');
      if (a.first.isEmpty) continue;
      for (var i = 0; i <= 1 && i + a.length <= tokens.length; i++) {
        if (tokens.sublist(i, i + a.length).join(' ') == a.join(' ')) {
          return i + a.length;
        }
      }
    }
    // Cümlenin ilk birkaç kelimesinde aranır; ortada geçmesi sayılmaz.
    for (var i = 0; i < tokens.length && i <= 2; i++) {
      if (i + wake.length <= tokens.length) {
        var match = true;
        for (var j = 0; j < wake.length; j++) {
          if (!near(tokens[i + j], wake[j])) match = false;
        }
        if (match) return i + wake.length;
      }
      // Küçük Türkçe modelin sözlüğünde "mami" yok; başka bir kelime olarak
      // duyar (denemede "hamit"). Bunlar yalnızca "hey" ile birlikte sayılır.
      if (normalizeSpeech(word) == defaultWakeWord &&
          i + 1 < tokens.length &&
          near(tokens[i], 'hey') &&
          (const {'hamit', 'hami', 'mama', 'mani', 'mali', 'nami'}
              .contains(tokens[i + 1]))) {
        return i + 2;
      }
      // Varsayılan sözcükte "mami" tek başına da yeterlidir (tam eşleşme).
      if (normalizeSpeech(word) == defaultWakeWord && tokens[i] == 'mami') {
        return i + 1;
      }
    }
    return null;
  }
}

/// Söylenen cümleye en çok benzeyen özel komut; yeterince benzemiyorsa null.
/// Yanlış komut çalıştırmamak için eşik yüksektir.
String? matchPhrase(String utterance, Iterable<String> phrases) {
  final heard = normalizeSpeech(utterance);
  if (heard.isEmpty) return null;
  String? best;
  var bestScore = 0.0;
  for (final phrase in phrases) {
    final wanted = normalizeSpeech(phrase);
    if (wanted.isEmpty) continue;
    final length = heard.length > wanted.length ? heard.length : wanted.length;
    final score = 1 - editDistance(heard, wanted) / length;
    if (score > bestScore) {
      best = phrase;
      bestScore = score;
    }
  }
  return bestScore >= 0.8 ? best : null;
}

CustomCommand? matchCommand(String utterance, List<CustomCommand> commands) {
  final phrase = matchPhrase(utterance, commands.map((c) => c.phrase));
  if (phrase == null) return null;
  return commands.firstWhere((c) => c.phrase == phrase);
}

/// MAMI konuşurken duyulan cümle "sus" demek mi? Hoparlörden kendi sesi de
/// duyulduğu için yalnızca tek başına söylenen kısa kalıplar sayılır.
bool isStopPhrase(String heard) {
  final t = normalizeSpeech(heard);
  return const {
        'dur', 'sus', 'yeter', 'dur artik', 'sus artik', 'tamam dur', //
        'tamam sus', 'mami dur', 'mami sus', 'hey mami dur', 'hey mami sus',
      }.contains(t) ||
      t.endsWith(' mami dur') ||
      t.endsWith(' mami sus');
}

/// Sürekli sohbeti bitiren sözler.
bool endsConversation(String heard) {
  final t = normalizeSpeech(heard);
  return isStopPhrase(heard) ||
      RegExp(r'^(tamam )?(bu kadar|kapat|gorusuruz|hosca kal|tesekkurler|'
              r'tesekkur ederim|sag ol|sagol|tamam)( mami)?$')
          .hasMatch(t);
}

/// Geçmişte başlık ve mesaj metninde arar.
List<Conversation> searchChats(List<Conversation> chats, String query) {
  final q = trLower(query.trim());
  if (q.isEmpty) return chats;
  return [
    for (final c in chats)
      if (trLower(c.title).contains(q) ||
          c.messages.any((m) => trLower(m.text).contains(q)))
        c
  ];
}

/// "bilgisayarda …" önekinden sonrası ya da "… bilgisayarda aç" cümlesinin
/// "… aç" hâli; bilgisayar anılmıyorsa null.
String? stripPcPrefix(String text) {
  final low = trLower(text);
  final m = RegExp(
          r'^\s*(bilgisayardaki|bilgisayardan|bilgisayarımdan|bilgisayarda|bilgisayarımda|bilgisayara|pc.de)(?=[\s,:])[\s,:]*')
      .firstMatch(low);
  if (m != null) {
    final rest = text.substring(m.end).trim();
    return rest.isEmpty ? null : rest;
  }
  // "bilgisayar firefox aç": ek söylenmese de komut bilgisayar içindir.
  final bare = RegExp(
          r'^\s*bilgisayar[\s,]+(?=.+ (?:aç|kapat|çal|durdur|başlat)[.!]?\s*$)')
      .firstMatch(low);
  if (bare != null) return text.substring(bare.end).trim();
  final end = RegExp(r' (bilgisayarda|bilgisayarımda) aç[.!]?\s*$').firstMatch(low);
  return end == null ? null : '${text.substring(0, end.start).trim()} aç';
}

/// Telefonda söylenen cümle bilgisayara mı gitmeli? Gidecekse gönderilecek
/// metni döndürür: "bilgisayarda …" ile başlayanlar ve bilgisayardaki özel
/// komutlara uyanlar.
String? routeToPc(String text, Iterable<String> pcPhrases) =>
    stripPcPrefix(text) ?? matchPhrase(text, pcPhrases);

/// Seslendirme için metni cümlelere böler; ilk cümle hemen okunabilsin diye.
List<String> splitSentences(String text, {int limit = 220}) {
  final out = <String>[];
  for (var part in text.split(RegExp(r'(?<=[.!?…:;])\s+|\n+'))) {
    part = part.trim();
    while (part.length > limit) {
      var cut = part.lastIndexOf(' ', limit);
      if (cut <= 0) cut = limit;
      out.add(part.substring(0, cut).trim());
      part = part.substring(cut).trim();
    }
    if (part.isNotEmpty) out.add(part);
  }
  return out;
}

/// Bilgisayardaki kamera penceresi için sesli istekler.
enum CameraAsk {
  open, close, normal, xray, effect, book, full, small, phone, computer,
  mouse, click, rightClick, doubleClick, scrollUp, scrollDown, //
}

const _open = r'(?: (?:aç|geç)| (?:modu|kipi|moduna|kipine|efekti)(?:nu|ni|nı)?(?: (?:aç|geç))?)';
final _cameraAsks = <CameraAsk, RegExp>{
  CameraAsk.open: RegExp(r'^kamerayı aç$'),
  CameraAsk.mouse:
      RegExp(r'^(?:el )?fare (?:modu(?:nu)?|kipi(?:ni)?) (?:aç|geç)$'),
  CameraAsk.click: RegExp(r'^(?:sol )?tıkla$'),
  CameraAsk.rightClick: RegExp(r'^sağ tıkla$'),
  CameraAsk.doubleClick: RegExp(r'^çift tıkla$'),
  CameraAsk.scrollUp: RegExp(r'^yukarı kaydır$'),
  CameraAsk.scrollDown: RegExp(r'^aşağı kaydır$'),
  CameraAsk.close:
      RegExp(r'^(?:kamerayı|(?:el )?fare (?:modunu|kipini)) kapat$'),
  CameraAsk.normal: RegExp(r'^normal (?:kamera(?:ya)?|mod(?:a|u)?)(?: (?:aç|geç))?$'),
  CameraAsk.xray: RegExp('^röntgen$_open\$'),
  CameraAsk.effect: RegExp('^efekt$_open\$'),
  CameraAsk.book: RegExp('^(?:kitap$_open|kitaplığı aç)\$'),
  CameraAsk.full: RegExp(r'^(?:kamerayı )?tam ekran(?: yap)?$'),
  CameraAsk.small: RegExp(r'^kamerayı küçült$'),
  CameraAsk.phone: RegExp(r'^telefon kamerası(?:na geç|nı aç)$'),
  CameraAsk.computer: RegExp(r'^bilgisayar kamerası(?:na geç|nı aç)$'),
};

/// Cümlenin tamamı bir kamera isteğiyse onu, değilse null döndürür.
CameraAsk? parseCameraAsk(String text) {
  final low = trLower(text.trim().replaceAll(RegExp(r'\s+'), ' '))
      .replaceAll(RegExp(r'[?.!,]+$'), '')
      .trim();
  for (final entry in _cameraAsks.entries) {
    if (entry.value.hasMatch(low)) return entry.key;
  }
  return null;
}

const _asciiWords = {
  'ac': 'aç', 'muzik': 'müzik', 'muzigi': 'müziği', 'muziği': 'müziği',
  'müzigi': 'müziği', 'sarki': 'şarkı', 'sarkiyi': 'şarkıyı',
  'kamerayi': 'kamerayı', 'bilgisayari': 'bilgisayarı', 'gorev': 'görev',
  'hatirlat': 'hatırlat', 'ayarlari': 'ayarları', 'rontgen': 'röntgen',
  'whatsaap': 'whatsapp', 'watsapp': 'whatsapp', //
};

/// Türkçe harfsiz ya da yanlış yazılan komut sözcüklerini düzeltir.
/// Yalnızca komut eşleştirmede kullanılır; modele özgün metin gider.
String fixTurkish(String text) => text
    .trim()
    .split(RegExp(r'\s+'))
    .map((w) => _asciiWords[trLower(w)] ?? w)
    .join(' ')
    .replaceFirstMapped(RegExp(r'\banemi( ara)$', caseSensitive: false),
        (m) => 'annemi${m[1]}');

/// "telefonda …" önekinden sonrası; yoksa null.
String? stripPhonePrefix(String text) {
  final m = RegExp(r'^\s*(telefonda|telefondan|telefonumda|telefonumdan)[\s,:]+')
      .firstMatch(trLower(text));
  if (m == null) return null;
  final rest = text.substring(m.end).trim();
  return rest.isEmpty ? null : rest;
}

/// Sık kullanılan sesli komutlar; tanıyıcının küçük yanlışlarını düzeltmek için.
/// Zıt komutlar ("aç"/"kapat") birlikte bulunur ki biri ötekine çevrilmesin.
const speechCommands = [
  'bilgisayarı aç', 'bilgisayarı kapat', 'bilgisayarı kilitle',
  'kilit ekranını aç', 'kamerayı aç', 'kamerayı kapat', 'fare modunu aç',
  'fare modunu kapat', 'sohbet modunu aç', 'sohbet modunu kapat', 'feneri aç',
  'feneri kapat', 'sesi aç', 'sesi kıs', 'sesi kapat', 'müziği aç',
  'müziği durdur', 'müziği kapat', 'saat kaç', 'bugün hava nasıl',
  'haberleri özetle', 'özet geç', 'son gelen maili oku',
  'bildirimleri oku', 'görevlerimi listele', 'ekran görüntüsü al', //
];

/// Whisper'ın sessizlikte uydurduğu bilinen cümleler.
const _phantoms = [
  'altyazi', 'altyazi mk', 'altyazi m k', 'izlediginiz icin tesekkurler',
  'izlediginiz icin tesekkur ederim', 'abone olmayi unutmayin', //
];

/// Çevrim dışı tanıyıcının çıktısını temizler: uydurmaları atar, kısa ve bir
/// komuta çok benzeyen cümleyi o komuta çevirir; diğerlerini aynen bırakır.
String tidyTranscript(String heard, [Iterable<String> extra = const []]) {
  final plain = normalizeSpeech(heard);
  if (plain.isEmpty || _phantoms.contains(plain)) return '';
  if (plain.split(' ').length > 6) return heard.trim();
  return matchPhrase(heard, [...extra, ...speechCommands]) ?? heard.trim();
}
