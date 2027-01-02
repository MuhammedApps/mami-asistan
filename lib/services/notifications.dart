import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mami_core/mami_core.dart';
import 'package:timezone/timezone.dart' as tz;

const _details = NotificationDetails(
    android: AndroidNotificationDetails('hatirlatici', 'Hatırlatıcılar',
        importance: Importance.max, priority: Priority.high));

/// Bildirim izni ilk hatırlatıcıda istenir, açılışta değil.
class AndroidScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  int _id(Reminder r) => r.id.hashCode & 0x7fffffff;

  Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
        settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    _ready = true;
  }

  @override
  Future<void> schedule(Reminder r) async {
    await _init();
    final granted = await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    if (granted == false) throw StateError('Bildirim izni verilmedi.');
    // Mutlak an UTC olarak verilir; saat dilimi veritabanı gerekmez.
    await _plugin.zonedSchedule(
        id: _id(r),
        title: 'MAMI Hatırlatıcı',
        body: r.text,
        scheduledDate: tz.TZDateTime.from(r.at.toUtc(), tz.UTC),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle);
  }

  @override
  Future<void> cancel(Reminder r) async {
    await _init();
    await _plugin.cancel(id: _id(r));
  }
}

/// Linux'ta zamanlama uygulama içindeki sayaçla yapılır; bu yüzden
/// hatırlatıcılar yalnızca MAMI açıkken çalışır.
class LinuxScheduler implements ReminderScheduler {
  @override
  Future<void> schedule(Reminder r) async {}
  @override
  Future<void> cancel(Reminder r) async {}

  /// Uygulama kapalıyken de gösterilecek tek seferlik bildirim (systemd).
  /// [at] null ise iptal eder.
  static Future<void> timer(String id, DateTime? at, String text) async {
    final unit = 'mami-${id.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '-')}';
    String two(int v) => v.toString().padLeft(2, '0');
    try {
      await Process.run('systemctl', ['--user', 'stop', '$unit.timer']);
      if (at == null) return;
      await Process.run('systemd-run', [
        '--user',
        '--unit=$unit',
        '--on-calendar=${at.year}-${two(at.month)}-${two(at.day)} '
            '${two(at.hour)}:${two(at.minute)}:00',
        'notify-send',
        '-a',
        'MAMI',
        'Otomasyon',
        '--',
        text,
      ]);
    } on ProcessException {
      // systemd yoksa yalnız uygulama açıkken çalışır.
    }
  }

  static Future<void> notify(String text) async {
    try {
      await Process.run('notify-send', ['-a', 'MAMI', 'Hatırlatıcı', '--', text]);
    } on ProcessException {
      // libnotify yoksa uygulama içi uyarı yine gösterilir.
    }
  }
}
