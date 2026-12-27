import 'dart:io';

import 'package:mami_asistan/app_state.dart';
import 'package:mami_asistan/services/capture.dart';
import 'package:mami_asistan/services/device.dart';
import 'package:mami_asistan/services/link.dart';
import 'package:mami_asistan/services/settings.dart';
import 'package:mami_asistan/services/voice.dart';
import 'package:mami_core/mami_core.dart';

class _Keys implements KeyStore {
  String value = '';
  @override
  bool get persistent => true;
  @override
  Future<String> read() async => value;
  @override
  Future<void> write(String key) async => value = key;
}

class _Silent implements Speaker, VoiceInput, ReminderScheduler {
  @override
  Future<void> speak(String text) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<String> listen({void Function(String)? onPartial}) async {
    listens++;
    return '';
  }

  int listens = 0;
  @override
  Future<void> finish() async {}
  @override
  Future<void> cancel([Object? reminder]) async {}
  @override
  Future<void> schedule(Reminder r) async {}
}

AppState fakeApp(Directory dir) {
  final silent = _Silent();
  final settings = Settings(null)..animation = AnimationLevel.off;
  final controller = AssistantController(
    stores: Stores(dir),
    gemini: GeminiClient(),
    research: ResearchService(),
    apiKey: () async => '',
    model: () => geminiDefaultModel,
    speaker: silent,
    device: LinuxDevice(),
    scheduler: silent,
    confirm: (_) async => false,
  );
  final link = LinkService(
      controller: controller,
      settings: settings,
      captures: CaptureService(Directory('${dir.path}/dosyalar')),
      secret: _Keys(),
      baseFile: File('${dir.path}/temel.json'),
      isHost: false);
  return AppState(
    controller: controller,
    settings: settings,
    keys: _Keys(),
    captures: CaptureService(Directory('${dir.path}/dosyalar'),
        monitorSource: () async => const []),
    voice: silent,
    link: link,
  );
}
