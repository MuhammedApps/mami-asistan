import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mami_core/mami_core.dart';
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'screens/shell.dart';
import 'services/capture.dart';
import 'services/device.dart';
import 'services/link.dart';
import 'services/notifications.dart';
import 'services/settings.dart';
import 'services/voice.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await createState(await getApplicationSupportDirectory());
  runApp(MamiApp(state));
  state.startBackgroundChecks();
  unawaited(state.link?.restore());
}

Future<AppState> createState(Directory dir) async {
  await dir.create(recursive: true);
  final settings = Settings(File('${dir.path}/ayarlar.json'));
  await settings.load();
  final stores = Stores(dir);
  await stores.load();
  final keys = SecureKeyStore();
  final android = Platform.isAndroid;
  double rate() => settings.speechRate;
  double pitch() => settings.speechPitch;
  final controller = AssistantController(
    stores: stores,
    gemini: GeminiClient(),
    research: ResearchService(),
    apiKey: keys.read,
    model: () => settings.model,
    speaker: android
        ? AndroidSpeaker(rate, pitch, () => settings.voiceName)
        : LinuxSpeaker(rate, pitch),
    fast: () => settings.fastReplies,
    device: android ? AndroidDevice() : LinuxDevice(),
    scheduler: android ? AndroidScheduler() : LinuxScheduler(),
    confirm: (_) async => false,
  );
  final captures = CaptureService(Directory('${dir.path}/dosyalar'));
  return AppState(
    controller: controller,
    settings: settings,
    keys: keys,
    captures: captures,
    link: LinkService(
        controller: controller,
        settings: settings,
        captures: captures,
        secret: SecureKeyStore('link_secret'),
        baseFile: File('${dir.path}/eslesme_temel.json')),
    voice:
        android ? AndroidVoiceInput() : LinuxVoiceInput(controller.transcribe),
  );
}

class MamiApp extends StatefulWidget {
  const MamiApp(this.state, {super.key});
  final AppState state;

  @override
  State<MamiApp> createState() => _MamiAppState();
}

class _MamiAppState extends State<MamiApp> {
  @override
  void initState() {
    super.initState();
    // Her cihaz işlemi bu onay penceresinden geçer.
    widget.state.controller.confirm = (action) async {
      final context = widget.state.navigatorKey.currentContext;
      if (context == null) return false;
      return confirmDialog(context, 'İzin veriyor musunuz?', action.description);
    };
  }

  @override
  Widget build(BuildContext context) => AppScope(
        state: widget.state,
        child: MaterialApp(
          title: 'MAMI Asistan',
          debugShowCheckedModeBanner: false,
          theme: mamiTheme(),
          navigatorKey: widget.state.navigatorKey,
          scaffoldMessengerKey: widget.state.messengerKey,
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Shell(),
        ),
      );
}
