import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import 'services/capture.dart';
import 'services/link.dart';
import 'services/notifications.dart';
import 'services/settings.dart';
import 'services/voice.dart';

enum Section {
  chat('Sohbet', Icons.chat_bubble_outline),
  tasks('Görevler', Icons.check_box_outlined),
  reminders('Hatırlatıcılar', Icons.notifications_none),
  files('Dosyalar', Icons.folder_open),
  research('Araştırma', Icons.search),
  pdf('PDF Okuyucu', Icons.picture_as_pdf_outlined),
  device('Cihaz Kontrolü', Icons.devices_other),
  link('Cihaz Eşleştirme', Icons.qr_code_2),
  settings('Ayarlar', Icons.settings_outlined);

  const Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Arayüzün tek durum nesnesi. Servisler dışarıdan verilir (test edilebilir).
class AppState extends ChangeNotifier {
  AppState({
    required this.controller,
    required this.settings,
    required this.keys,
    required this.captures,
    required this.voice,
    this.link,
  }) {
    controller.onChange = notifyListeners;
    link?.addListener(notifyListeners);
    link?.onMessage = toast;
  }

  final AssistantController controller;
  final Settings settings;
  final KeyStore keys;
  final CaptureService captures;
  final VoiceInput voice;
  final LinkService? link;

  final messengerKey = GlobalKey<ScaffoldMessengerState>();
  final navigatorKey = GlobalKey<NavigatorState>();
  final inputFocus = FocusNode();

  Section section = Section.chat;
  Attachment? pending;
  Attachment? pdfDocument;
  String partial = '';
  bool online = false;
  int? battery;
  bool micActive = false;
  bool showInput = false;
  final _timers = <Timer>[];

  Stores get stores => controller.stores;

  /// null: henüz bilinmiyor.
  bool? hasKey;

  Future<void> refreshKey() async {
    hasKey = (await keys.read()).isNotEmpty;
    notifyListeners();
  }

  /// Açılışta çağrılır; testlerde çağrılmaz.
  void startBackgroundChecks() {
    refreshKey();
    _checkStatus();
    _checkReminders();
    _timers
      ..add(Timer.periodic(const Duration(seconds: 30), (_) => _checkStatus()))
      ..add(Timer.periodic(
          const Duration(seconds: 15), (_) => _checkReminders()));
  }

  Future<void> _checkStatus() async {
    try {
      final r = await InternetAddress.lookup('generativelanguage.googleapis.com')
          .timeout(const Duration(seconds: 5));
      online = r.isNotEmpty;
    } catch (_) {
      online = false;
    }
    try {
      battery = await Battery().batteryLevel;
    } catch (_) {
      battery = null;
    }
    notifyListeners();
  }

  Future<void> _checkReminders() async {
    for (final r in await controller.takeDueReminders()) {
      if (Platform.isLinux) await LinuxScheduler.notify(r.text);
      toast('⏰ ${r.text}', duration: const Duration(minutes: 5));
    }
  }

  void toast(String message,
      {Duration duration = const Duration(seconds: 4)}) {
    messengerKey.currentState?.showSnackBar(SnackBar(
        content: Text(message), duration: duration, showCloseIcon: true));
  }

  void go(Section s) {
    section = s;
    notifyListeners();
  }

  void openKeyboard() {
    section = Section.chat;
    showInput = true;
    notifyListeners();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => inputFocus.requestFocus());
  }

  void refresh() => notifyListeners();

  Future<void> send(String text) async {
    final attachment = pending;
    if (text.trim().isEmpty && attachment == null) return;
    if (micActive) await voice.cancel();
    pending = null;
    section = Section.chat;
    notifyListeners();
    await controller.send(text,
        attachment: attachment, speak: settings.speakReplies);
    final warning = controller.warning;
    if (warning != null) toast(warning);
  }

  Future<void> toggleMic() async {
    if (micActive) {
      await voice.finish();
      return;
    }
    controller.stop();
    section = Section.chat;
    micActive = true;
    partial = '';
    controller.setState(AssistantState.listening);
    var heard = '';
    try {
      heard = await voice.listen(onPartial: (p) {
        partial = p;
        notifyListeners();
      });
    } catch (e) {
      toast('$e');
    }
    final stopped = controller.state != AssistantState.listening;
    micActive = false;
    partial = '';
    if (!stopped) controller.setState(AssistantState.idle);
    notifyListeners();
    if (!stopped && heard.trim().isNotEmpty) await send(heard);
  }

  Future<void> stopAll() async {
    controller.stop();
    if (micActive) await voice.cancel();
  }

  Future<void> _attach(Future<Attachment?> Function() source) async {
    try {
      final a = await source();
      if (a == null) return;
      pending = a;
      section = Section.chat;
      showInput = true;
      notifyListeners();
    } catch (e) {
      toast('$e');
    }
  }

  Future<void> attachFile() => _attach(captures.pickFile);
  Future<void> takePhoto() => _attach(captures.takePhoto);
  Future<void> screenshot() {
    if (Platform.isLinux) {
      toast('3 saniye içinde ekran görüntüsü alınacak…',
          duration: const Duration(seconds: 3));
    }
    return _attach(captures.screenshot);
  }

  void askAbout(Attachment a) {
    pending = a;
    openKeyboard();
  }

  Future<void> openPdfPicker() async {
    try {
      final a = await captures
          .pickFile(extensions: ['pdf', 'docx', 'txt', 'md', 'csv']);
      if (a == null) return;
      pdfDocument = a;
      section = Section.pdf;
      notifyListeners();
    } catch (e) {
      toast('$e');
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    inputFocus.dispose();
    link?.dispose();
    super.dispose();
  }
}

/// AppState'i ağaca dağıtır.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
