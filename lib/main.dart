import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mami_core/mami_core.dart';
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'screens/modules.dart';
import 'screens/shell.dart';
import 'services/autostart.dart';
import 'services/capture.dart';
import 'services/device.dart';
import 'services/engine.dart';
import 'services/link.dart';
import 'services/notifications.dart';
import 'services/own_voice.dart';
import 'services/permissions.dart';
import 'services/settings.dart';
import 'services/voice.dart';
import 'services/whisper.dart';
import 'services/wake.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await createState(await getApplicationSupportDirectory());
  runApp(MamiApp(state));
  // İzinler ilk açılışta istenir; Android verilen izni uygulama
  // kaldırılana kadar saklar (verilmişse tekrar sorulmaz).
  if (Platform.isAndroid) await requestPermissions();
  state.startBackgroundChecks();
  if (Platform.isLinux && !state.settings.permissionsAsked) {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => unawaited(askDesktopPermissions(state)));
  }
  unawaited(state.link?.restore());
  final guard = state.controller.speaker;
  final speaker = guard is EchoGuard ? guard.inner : guard;
  if (speaker is OwnSpeaker) unawaited(speaker.warmUp());
}

Future<AppState> createState(Directory dir) async {
  await dir.create(recursive: true);
  final settings = Settings(File('${dir.path}/ayarlar.json'));
  await settings.load();
  // Sohbet geçmişi, anahtarı güvenli kasada duran AES-256 ile şifrelenir.
  final historyKey = SecureKeyStore('history_key');
  final vault = Vault(() async {
    var key = await historyKey.read();
    if (!historyKey.persistent) return null;
    if (key.isEmpty) {
      key = PairingInfo.newKey();
      await historyKey.write(key);
    }
    return historyKey.persistent ? key : null;
  });
  final stores = Stores(dir, vault: vault);
  await stores.load();
  final keys = SharedKeyStore(
      SecureKeyStore(), SecureKeyStore('gemini_api_key_time'));
  final android = Platform.isAndroid;
  double rate() => settings.speechRate;
  double pitch() => settings.speechPitch;
  final wake = WakeListener(
      android ? AndroidSpeechEngine() : LinuxSpeechEngine());
  bool pink() => settings.femaleVoice;
  final femaleModel =
      femaleVoiceModel(Directory('${dir.path}/kadin_sesi'));
  final speaker = OwnSpeaker(
      () => settings.ownVoice && settings.voiceChoice != 'cihaz',
      rate,
      android
          ? AndroidSpeaker(rate, () => pink() ? 1.15 : pitch(),
              () => settings.voiceName)
          : LinuxSpeaker(rate, pitch, female: pink));
  speaker.female =
      () => pink() && femaleModel.installed ? femaleModel.directory : null;
  final controller = AssistantController(
    stores: stores,
    gemini: GeminiClient(),
    research: ResearchService(),
    apiKey: keys.read,
    model: () => settings.strongAnswers ? geminiStrongModel : settings.model,
    speaker: EchoGuard(speaker),
    fast: () => settings.fastReplies,
    webSearch: () => settings.webSearch,
    device: android ? AndroidDevice() : LinuxDevice(),
    scheduler: android ? AndroidScheduler() : LinuxScheduler(),
    confirm: (_) async => false,
  )
    ..autoRun = (() => settings.autoRun)
    ..shield = (() => settings.privacyShield)
    ..readFile = vault.readFile;
  controller.isPc = !android;
  controller.news = NewsService();
  // Kullanıcının isteği: bilgisayar açılınca MAMI de açılsın (bir kez açılır,
  // Ayarlar'dan kapatılabilir).
  if (!android && !settings.autostartSet) {
    try {
      setAutostart(true);
      settings.autostartSet = true;
      await settings.save();
    } catch (_) {}
  }
  if (android) controller.notifications = AndroidDevice.notifications;
  final deepModel = DeepModel(
      Directory('${dir.path}/whisper'));
  final deepRecognizer = DeepRecognizer(deepModel);
  controller.locate = () async => settings.locationCity;
  final captures =
      CaptureService(Directory('${dir.path}/dosyalar'), vault: vault);
  // Eski sürümden kalan şifresiz dosyalar açılışı bekletmeden şifrelenir.
  unawaited(captures.protectAll());
  final state = AppState(
    controller: controller,
    settings: settings,
    keys: keys,
    captures: captures,
    wake: wake,
    link: LinkService(
        controller: controller,
        keys: KeySync(keys.shared, keys.put),
        settings: settings,
        captures: captures,
        secret: SecureKeyStore('link_secret'),
        baseFile: File('${dir.path}/eslesme_temel.json')),
    voice: DeepVoiceInput(
        () => settings.deepListening && deepModel.installed,
        PcmVoiceInput(
            (wav) async => tidyTranscript(
                await deepRecognizer.transcribe(wav),
                controller.stores.commands.items.map((c) => c.phrase)),
            android ? androidMic : linuxMic,
            maxSeconds: 28),
        SwitchingVoiceInput(
        () async {
          if (!settings.ownEngine) return true;
          if (!settings.strongListening) return false;
          try {
            await InternetAddress.lookup('google.com')
                .timeout(const Duration(seconds: 1));
            return true;
          } catch (_) {
            return false;
          }
        },
        OwnVoiceInput(wake),
        android
            ? AndroidVoiceInput()
            : PcmVoiceInput(controller.transcribe, linuxMic))),
  );
  state.femaleModel = femaleModel;
  state.section = Section.home;
  state.deepModel = deepModel;
  state.deepRecognizer = deepRecognizer;
  state.mailPassword = SecureKeyStore('mail_password');
  state.githubToken = SecureKeyStore('github_token');
  state.windyKey = SecureKeyStore('windy_api_key');
  controller.webcamKey = state.windyKey!.read;
  state.altKeys = {
    for (final name in altProviders.keys) name: SecureKeyStore('${name}_key')
  };
  return state;
}

Future<void> askDesktopPermissions(AppState state) async {
  final context = state.navigatorKey.currentContext;
  if (context == null) return;
  final ok = await confirmDialog(
      context,
      'MAMI izinleri',
      'MAMI şunları kullanmak istiyor: mikrofon, kamera, ekran görüntüsü ve '
          'eşleşen telefondan komut alma. Her birini Ayarlar > İzinler '
          'bölümünden değiştirebilirsiniz.');
  final s = state.settings;
  s.allowMic = s.allowCamera = s.allowScreen = s.allowRemote = ok;
  s.permissionsAsked = true;
  await s.save();
  state.refresh();
  await state.applyWake();
}

class MamiApp extends StatefulWidget {
  const MamiApp(this.state, {super.key});
  final AppState state;

  @override
  State<MamiApp> createState() => _MamiAppState();
}

class _MamiAppState extends State<MamiApp> {
  late final _life = AppLifecycleListener(
      onResume: () => unawaited(widget.state.checkAssist()));

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _life;
    // Her cihaz işlemi bu onay penceresinden geçer.
    widget.state.controller.privacyGate = (outgoing) async {
      final context = widget.state.navigatorKey.currentContext;
      if (context == null) return Consent.cancel;
      return consentDialog(context, outgoing);
    };
    widget.state.controller.confirm = (action) async {
      final context = widget.state.navigatorKey.currentContext;
      if (context == null) return false;
      return confirmDialog(context, 'İzin veriyor musunuz?', action.description);
    };
  }

  @override
  Widget build(BuildContext context) => AppScope(
        state: widget.state,
        child: ValueListenableBuilder<String>(
          valueListenable: widget.state.look,
          builder: (context, look, _) => MaterialApp(
          title: 'MAMI Asistan',
          debugShowCheckedModeBanner: false,
          theme: mamiTheme(),
          navigatorKey: widget.state.navigatorKey,
          scaffoldMessengerKey: widget.state.messengerKey,
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Shell(key: ValueKey(look)),
          ),
        ),
      );
}
