import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mami_asistan/theme.dart';
import 'package:mami_asistan/app_state.dart';
import 'package:mami_asistan/main.dart';
import 'package:mami_asistan/screens/library_view.dart';
import 'package:mami_asistan/services/device.dart';
import 'package:mami_asistan/services/voice.dart';
import 'package:mami_core/mami_core.dart';

import 'fakes.dart';

void main() {
  late Directory dir;
  late AppState app;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mami_ui');
    app = fakeApp(dir);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MamiApp(app));
    await tester.pumpAndSettle();
  }

  for (final size in const [
    Size(360, 740),
    Size(800, 600),
    Size(1024, 700),
    Size(1366, 768),
  ]) {
    testWidgets('tüm ekranlar ${size.width.toInt()} px genişlikte taşmaz',
        (tester) async {
      await open(tester, size);
      for (final section in Section.values) {
        app.go(section);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: section.label);
      }
    });
  }

  testWidgets('masaüstünde referans panelleri görünür', (tester) async {
    await open(tester, const Size(1366, 860));
    for (final text in [
      'MAMI ASİSTAN',
      'HIZLI ERİŞİM',
      'AKTİF GÖREVLER',
      'HATIRLATICILAR',
      'SİSTEM DURUMU',
      'Size nasıl yardımcı olabilirim?',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('ana sayfa gerçek verileri gösterir ve taşmaz', (tester) async {
    app.stores.tasks.items.add(Task(id: '1', title: 'Deneme görevi'));
    app.section = Section.home;
    for (final size in const [
      Size(360, 740),
      Size(1024, 700),
      Size(1366, 860),
    ]) {
      await open(tester, size);
      expect(tester.takeException(), isNull);
      expect(find.text('Merhaba! 👋'), findsOneWidget);
    }
    expect(find.text('Deneme görevi'), findsOneWidget);
    // Ana sayfadan çıkınca yenileme zamanlayıcısı kapanır.
    app.go(Section.chat);
    await tester.pumpAndSettle();
  });

  testWidgets('bilgisayarda kamera küçük pencerede açılır', (tester) async {
    await open(tester, const Size(1366, 768));
    await app.takePhoto();
    await tester.pump();
    // Süreç başlatmanın bıraktığı sıfır süreli zamanlayıcı çalışsın.
    await tester.pump(const Duration(milliseconds: 100));
    final close = find.byTooltip('Kamerayı kapat');
    expect(close, findsOneWidget);
    await tester.tap(find.byTooltip('Tam ekran'));
    await tester.pump();
    expect(find.byTooltip('Küçült'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Küçült'));
    await tester.pump();
    // Sesle tam ekran ve telefon kamerası; eşleşme yoksa açıklama görünür.
    app.controller.camera!(CameraAsk.full);
    await tester.pump();
    expect(find.byTooltip('Küçült'), findsOneWidget);
    app.controller.camera!(CameraAsk.small);
    app.controller.camera!(CameraAsk.phone);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('telefonu'), findsOneWidget);
    expect(find.text('Nasıl kullanılır?'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Ekranı kapatmaz: sohbet görünür kalır.
    expect(find.text('Size nasıl yardımcı olabilirim?'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(close, findsNothing);
  });

  testWidgets('kitaplık el hareketi olaylarıyla kullanılır', (tester) async {
    LibraryView.online = false;
    app.stores.books.items.add(Book(
        id: '1', title: 'Deneme Kitabı', author: 'Yazar', notes: ['ilk not']));
    final key = GlobalKey<LibraryViewState>();
    await tester.pumpWidget(MaterialApp(
        home: Center(
            child: SizedBox(
                width: 260,
                height: 260,
                child: Material(child: LibraryView(key: key, app))))));
    expect(find.text('Deneme Kitabı'), findsOneWidget);

    key.currentState!.handle('point 0.15 0.30');
    key.currentState!.handle('select 0.15 0.30');
    await tester.pump();
    expect(find.byTooltip('Rafa koy'), findsOneWidget);

    key.currentState!.handle('swipe left');
    await tester.pump();
    expect(find.text('• ilk not'), findsOneWidget);

    key.currentState!.handle('fist');
    key.currentState!.handle('point -1 -1');
    await tester.pump();
    expect(find.byTooltip('Kitap ekle'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('klavye düğmesi mobilde yazı alanını açar', (tester) async {
    await open(tester, const Size(360, 740));
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Klavye'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('cihaz işlemi onay penceresi gösterir', (tester) async {
    await open(tester, const Size(1366, 768));
    final result = app.controller
        .performAction(const DeviceAction(ActionType.setVolume, '20'));
    await tester.pumpAndSettle();
    expect(find.text('Ses düzeyini %20 yap'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(await result, 'İşlem iptal edildi.');
  });

  test('.desktop dosyalarında Türkçe ada göre uygulama bulunur', () async {
    File('${dir.path}/org.ornek.Calc.desktop').writeAsStringSync(
        '[Desktop Entry]\nName=Calculator\nName[tr]=Hesap Makinesi\n');
    expect(await findDesktopId('hesap makinesi', [dir]), 'org.ornek.Calc');
    expect(await findDesktopId('olmayan', [dir]), isNull);
  });

  test('ses algılayıcı gürültüye uyar, kısık kayıt yükseltilir', () {
    final gate = SpeechGate();
    for (var i = 0; i < 20; i++) {
      gate.add(0.01, 3200);
    }
    expect(gate.spoke, isFalse);
    gate.add(0.12, 3200);
    expect(gate.spoke, isTrue);
    final quiet = Uint8List.fromList([0xe8, 0x03, 0x18, 0xfc]); // ±1000
    final loud = ByteData.sublistView(normalizePcm(quiet));
    expect(loud.getInt16(0, Endian.little), 8000);
  });

  test('WAV başlığı ve ses düzeyi', () {
    final wav = wavFromPcm(Uint8List(3200), 16000);
    expect(wav.length, 3244);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(rmsLevel(Uint8List(100)), 0);
  });

  testWidgets('küreye dokunmak dinlemeyi başlatır', (tester) async {
    await open(tester, const Size(390, 844));
    await tester.tap(find.byKey(const Key('kure')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect((app.voice as dynamic).listens, 1);
  });

  testWidgets('anahtar yokken alma bağlantısı görünür', (tester) async {
    await app.refreshKey();
    for (final size in const [Size(360, 740), Size(1366, 768)]) {
      await open(tester, size);
      expect(find.text('Ücretsiz API anahtarı al'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  test('telefondan gelen özel komut bilgisayarda çalışır', () async {
    app.stores.commands.items.add(
        CustomCommand(id: '1', phrase: 'dosya oluştur', run: 'touch "${dir.path}/oldu"'));
    expect(await app.link!.runVoiceCommand('Dosya oluştur'),
        '"dosya oluştur" çalıştırıldı.');
    expect(File('${dir.path}/oldu').existsSync(), isTrue);
    app.settings.allowRemote = false;
    expect(await app.link!.runVoiceCommand('dosya oluştur'), contains('kapalı'));
  });

  testWidgets('ayarlardan açık tema seçilir', (tester) async {
    // Kaydırma gerekmesin diye uzun bir ekran.
    tester.view
      ..physicalSize = const Size(800, 8000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MamiApp(app));
    app.go(Section.settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Açık tema'));
    await tester.pumpAndSettle();
    expect(app.settings.lightTheme, isTrue);
    final context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).brightness, Brightness.light);
    expect(tester.takeException(), isNull);
    MamiColors.light = false;
  });

  for (final size in const [Size(390, 844), Size(1280, 720)]) {
    testWidgets('yeni modül ekranları taşmadan açılır ${size.width}',
        (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      app.stores.tasks.items
          .add(Task(id: '1', title: 'Robotik yarışması sunumu'));
      app.stores.memory.items
          .add(MemoryItem(id: '2', text: 'Robotik yarışması cuma günü'));
      await tester.pumpWidget(MamiApp(app));
      for (final s in [
        Section.brain,
        Section.research,
        Section.security,
        Section.automation,
        Section.skills,
        Section.mission,
        Section.coach,
        Section.code,
        Section.creator,
        Section.projects,
        Section.email,
        Section.webcams
      ]) {
        app.go(s);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: s.label);
      }
    });
  }

  testWidgets('arama ve bildirim düğmeleri etiketlidir ve açılır',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1366, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MamiApp(app));
    app.go(Section.email);
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    app.go(Section.home);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ara (Ctrl+K)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Ara'), 'proje mer');
    await tester.pumpAndSettle();
    expect(find.text('Proje Merkezi'), findsWidgets);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
