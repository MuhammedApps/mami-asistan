// Arayüz görüntülerini üretir (test/screenshots/):
//   SCREENSHOTS=1 flutter test --update-goldens test/screenshot_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mami_asistan/app_state.dart';
import 'package:mami_asistan/main.dart';
import 'package:mami_core/mami_core.dart';

import 'fakes.dart';

Future<void> _font(String family, String file) async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final path = '$root/bin/cache/artifacts/material_fonts/$file';
  final bytes = File(path).readAsBytesSync();
  await (FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(bytes))))
      .load();
}

void main() {
  final enabled = Platform.environment['SCREENSHOTS'] == '1';
  late Directory dir;
  late AppState app;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mami_shot');
    app = fakeApp(dir)..settings.userName = 'Muhammed';
    app.stores.tasks.items.addAll([
      Task(id: '1', title: 'PDF Analizi – Proje Raporu', progress: 60),
      Task(id: '2', title: 'Araştırma – Yapay Zeka Trendleri', progress: 80),
      Task(id: '3', title: 'Kod İnceleme', progress: 30),
    ]);
    app.stores.reminders.items.addAll([
      Reminder(id: '1', text: 'Toplantı', at: DateTime(2030, 1, 1, 18)),
      Reminder(id: '2', text: 'Proje Teslimi', at: DateTime(2030, 1, 1, 20, 30)),
    ]);
  });
  tearDown(() => dir.delete(recursive: true));

  final shots = {
    'masaustu': (const Size(1280, 800), Section.chat),
    'ana_masaustu': (const Size(1366, 900), Section.home),
    'ana_mobil': (const Size(390, 844), Section.home),
    'mobil_sohbet': (const Size(390, 844), Section.chat),
    'mobil_gorevler': (const Size(390, 844), Section.tasks),
    'brain_mobil': (const Size(390, 844), Section.brain),
    'guvenlik_mobil': (const Size(390, 844), Section.security),
    'mobil_ayarlar': (const Size(390, 844), Section.settings),
  };
  for (final MapEntry(key: name, value: (size, section)) in shots.entries) {
    testWidgets(name, (tester) async {
      await tester.runAsync(() async {
        await _font('Roboto', 'Roboto-Regular.ttf');
        await _font('MaterialIcons', 'MaterialIcons-Regular.otf');
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      app.section = section;
      await tester.pumpWidget(MamiApp(app));
      await tester.pumpAndSettle();
      await expectLater(
          find.byType(MaterialApp), matchesGoldenFile('screenshots/$name.png'));
    }, skip: !enabled);
  }
}
