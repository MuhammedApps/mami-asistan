import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mami_core/mami_core.dart';

enum AnimationLevel { full, low, off }

/// Kalın (erkek) ton. 1.0 motorun özgün sesidir.
const defaultPitch = 0.75;

class Settings {
  Settings(this.file);
  final File? file;

  String userName = '';
  String model = geminiDefaultModel;
  bool speakReplies = true;
  double speechRate = 1.0;
  double speechPitch = defaultPitch;
  /// Android ses adı; boşsa sistemin Türkçe sesi.
  String voiceName = '';
  bool fastReplies = true;
  bool webSearch = true;
  bool linkEnabled = false;
  AnimationLevel animation = AnimationLevel.full;
  bool lightTheme = false;

  /// Modüller (Ayarlar'dan açılıp kapatılır).
  bool privacyShield = true;
  bool brainMap = true;
  bool deepResearch = true;
  bool automations = true;
  bool skills = true;
  bool mission = true;
  bool coach = true;
  bool codeShop = true;
  bool creator = true;
  bool webcams = true;

  /// Android: "Hey MAMI" sürekli dinlemesi.
  bool wakeEnabled = true;
  String wakeWord = defaultWakeWord;

  /// Kullanıcının verdiği görevler onay sorulmadan yapılsın.
  bool autoRun = true;

  /// Bilgisayarda sistem izin listesi olmadığı için uygulama içi izinler.
  bool permissionsAsked = false;
  bool allowMic = true;
  bool allowCamera = true;
  bool allowScreen = true;
  bool allowRemote = true;

  /// Ekran analizi hedefi: '' her seferinde sor, 'all', 'region' veya ekran adı.
  String screenTarget = '';

  /// MAMI'nin kendi dinleme motoru ve sesi (kapalıysa sistemin/Gemini'nin).
  bool ownEngine = true;
  bool ownVoice = true;

  /// MAMI sesi: '' otomatik (pembede kadın), 'erkek', 'kadin', 'cihaz'.
  String voiceChoice = '';

  /// Elle yapılan seçim tema değişince ezilmez.
  bool get femaleVoice =>
      voiceChoice == 'kadin' ||
      (voiceChoice.isEmpty &&
          accent == 'pembe' &&
          ownVoice &&
          voiceName.isEmpty);

  /// İnternetli tanıyıcı ve daha güçlü yanıt modeli.
  bool strongListening = true;

  /// İndirilen güçlü çevrim dışı model kullanılsın mı.
  bool deepListening = true;

  /// Konum izniyle bulunan şehir ve iznin bir kez sorulmuş olması.
  String locationCity = '';
  bool askedLocation = false;

  /// Sabah özeti, saati ("SS:DD") ve son okunduğu gün.
  bool briefing = false;
  String briefingTime = '08:00';
  String briefedOn = '';

  /// Sesli yanıttan sonra tekrar dinle.
  bool continuous = true;
  bool strongAnswers = false;

  /// Kamera penceresinin seçilen boyutu; 0: otomatik.
  double cameraSize = 0;

  /// Kürenin yanındaki portre: '' yok (varsayılan), yoksa
  /// cihazdan seçilen görsel.
  String portrait = '';

  /// Renk: mavi, kirmizi, siyah, pembe. Pembede kadın sesi kullanılır.
  String accent = 'mavi';

  /// Bilgisayarda: telefonun parmak iziyle kilit açmasına izin.
  bool allowUnlock = false;

  /// Telefonda yeni bildirim gelince haber ver.
  bool announce = true;

  /// Bilgisayarda otomatik başlatma bir kez açıldı mı?
  bool autostartSet = false;

  /// Açılışta küçük canlı sohbet penceresi (bilgisayar).
  bool miniLive = true;
  String mailHost = 'imap.gmail.com';
  String mailUser = '';

  /// 'gemini', 'groq' ya da 'xai'.
  String provider = 'gemini';
  Map<String, String> altModels = {};

  /// Uyandırma sözcüğünün tanıyıcıda duyulan biçimleri.
  List<String> wakeAliases = [];

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      userName = j['userName'] as String? ?? '';
      model = j['model'] as String? ?? geminiDefaultModel;
      // Eski varsayılanı kullananlar bir kez hızlı modele geçirilir.
      if (j['speedVersion'] == null && model == 'gemini-3.8-flash') {
        model = geminiDefaultModel;
      }
      speakReplies = j['speakReplies'] as bool? ?? true;
      speechRate = (j['speechRate'] as num? ?? 1).toDouble();
      speechPitch = (j['speechPitch'] as num? ?? defaultPitch).toDouble();
      voiceName = j['voiceName'] as String? ?? '';
      fastReplies = j['fastReplies'] as bool? ?? true;
      webSearch = j['webSearch'] as bool? ?? true;
      linkEnabled = j['linkEnabled'] as bool? ?? false;
      animation = AnimationLevel.values.asNameMap()[j['animation']] ??
          AnimationLevel.full;
      lightTheme = j['lightTheme'] as bool? ?? false;
      privacyShield = j['privacyShield'] as bool? ?? true;
      brainMap = j['brainMap'] as bool? ?? true;
      deepResearch = j['deepResearch'] as bool? ?? true;
      automations = j['automations'] as bool? ?? true;
      skills = j['skills'] as bool? ?? true;
      mission = j['mission'] as bool? ?? true;
      coach = j['coach'] as bool? ?? true;
      codeShop = j['codeShop'] as bool? ?? true;
      creator = j['creator'] as bool? ?? true;
      webcams = j['webcams'] as bool? ?? true;
      wakeEnabled = j['wakeEnabled'] as bool? ?? true;
      wakeWord = j['wakeWord'] as String? ?? defaultWakeWord;
      autoRun = j['autoRun'] as bool? ?? true;
      permissionsAsked = j['permissionsAsked'] as bool? ?? false;
      allowMic = j['allowMic'] as bool? ?? true;
      allowCamera = j['allowCamera'] as bool? ?? true;
      allowScreen = j['allowScreen'] as bool? ?? true;
      allowRemote = j['allowRemote'] as bool? ?? true;
      screenTarget = j['screenTarget'] as String? ?? '';
      ownEngine = j['ownEngine'] as bool? ?? true;
      ownVoice = j['ownVoice'] as bool? ?? true;
      voiceChoice = j['voiceChoice'] as String? ?? '';
      strongListening = j['strongListening'] as bool? ?? true;
      deepListening = j['deepListening'] as bool? ?? true;
      locationCity = j['locationCity'] as String? ?? '';
      askedLocation = j['askedLocation'] as bool? ?? false;
      continuous = j['continuous'] as bool? ?? true;
      briefing = j['briefing'] as bool? ?? false;
      final time = j['briefingTime'] as String? ?? '';
      if (RegExp(r'^\d{2}:\d{2}$').hasMatch(time)) briefingTime = time;
      briefedOn = j['briefedOn'] as String? ?? '';
      // Güçlü model yavaştı; bir kez hızlıya alınır, sonra seçim korunur.
      strongAnswers = (j['speedVersion'] as num? ?? 0) >= 2 &&
          (j['strongAnswers'] as bool? ?? false);
      cameraSize = (j['cameraSize'] as num? ?? 0).toDouble();
      portrait = j['portrait'] as String? ?? '';
      if (portrait == 'off') portrait = '';
      accent = j['accent'] as String? ?? 'mavi';
      allowUnlock = j['allowUnlock'] as bool? ?? false;
      announce = j['announce'] as bool? ?? true;
      autostartSet = j['autostartSet'] as bool? ?? false;
      miniLive = j['miniLive'] as bool? ?? true;
      mailHost = j['mailHost'] as String? ?? 'imap.gmail.com';
      mailUser = j['mailUser'] as String? ?? '';
      provider = j['provider'] as String? ?? 'gemini';
      altModels = {
        for (final e in (j['altModels'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}'
      };
      wakeAliases = [for (final a in j['wakeAliases'] as List? ?? const []) '$a'];
    } catch (_) {}
  }

  Future<void> save() async {
    await file?.writeAsString(jsonEncode({
      'userName': userName,
      'model': model,
      'speedVersion': 2,
      'speakReplies': speakReplies,
      'speechRate': speechRate,
      'animation': animation.name,
      'speechPitch': speechPitch,
      'voiceName': voiceName,
      'fastReplies': fastReplies,
      'webSearch': webSearch,
      'linkEnabled': linkEnabled,
      'lightTheme': lightTheme,
      'privacyShield': privacyShield,
      'brainMap': brainMap,
      'deepResearch': deepResearch,
      'automations': automations,
      'skills': skills,
      'mission': mission,
      'coach': coach,
      'codeShop': codeShop,
      'creator': creator,
      'webcams': webcams,
      'wakeEnabled': wakeEnabled,
      'wakeWord': wakeWord,
      'autoRun': autoRun,
      'permissionsAsked': permissionsAsked,
      'allowMic': allowMic,
      'allowCamera': allowCamera,
      'allowScreen': allowScreen,
      'allowRemote': allowRemote,
      'screenTarget': screenTarget,
      'ownEngine': ownEngine,
      'ownVoice': ownVoice,
      'voiceChoice': voiceChoice,
      'strongListening': strongListening,
      'deepListening': deepListening,
      'locationCity': locationCity,
      'askedLocation': askedLocation,
      'continuous': continuous,
      'briefing': briefing,
      'briefingTime': briefingTime,
      'briefedOn': briefedOn,
      'strongAnswers': strongAnswers,
      'cameraSize': cameraSize,
      'portrait': portrait,
      'accent': accent,
      'allowUnlock': allowUnlock,
      'announce': announce,
      'autostartSet': autostartSet,
      'miniLive': miniLive,
      'mailHost': mailHost,
      'mailUser': mailUser,
      'provider': provider,
      'altModels': altModels,
      'wakeAliases': wakeAliases,
    }));
  }
}

abstract interface class KeyStore {
  /// false ise anahtar yalnızca bu oturumda bellekte tutulur.
  bool get persistent;
  Future<String> read();
  Future<void> write(String key);
}

/// Android Keystore / Linux Secret Service (libsecret). Kasa yoksa anahtar
/// diske düz metin YAZILMAZ; yalnızca bellekte tutulur.
class SecureKeyStore implements KeyStore {
  SecureKeyStore([this._name = 'gemini_api_key']);
  final String _name;
  final _storage = const FlutterSecureStorage();
  String? _cache;

  @override
  bool persistent = true;

  @override
  Future<String> read() async {
    if (_cache != null) return _cache!;
    try {
      _cache = await _storage.read(key: _name) ?? '';
      persistent = true;
      return _cache!;
    } catch (_) {
      persistent = false;
      return '';
    }
  }

  @override
  Future<void> write(String key) async {
    _cache = key.trim();
    try {
      if (_cache!.isEmpty) {
        await _storage.delete(key: _name);
      } else {
        await _storage.write(key: _name, value: _cache);
      }
      persistent = true;
    } catch (_) {
      persistent = false;
    }
  }
}

/// Eşleşen cihazla paylaşılan anahtar: değişiklik zamanı da saklanır.
class SharedKeyStore implements KeyStore {
  SharedKeyStore(this.value, this.time);
  final KeyStore value;
  final KeyStore time;

  @override
  bool get persistent => value.persistent;

  @override
  Future<String> read() => value.read();

  @override
  Future<void> write(String key) => put(
      SharedKey(key.trim(), DateTime.now().millisecondsSinceEpoch));

  Future<void> put(SharedKey key) async {
    await value.write(key.value);
    await time.write('${key.at}');
  }

  Future<SharedKey> shared() async {
    final key = await value.read();
    final at = int.tryParse(await time.read());
    // Eski sürümden kalan anahtarın zamanı yoktur.
    return SharedKey(key, at ?? (key.isEmpty ? 0 : 1));
  }
}
