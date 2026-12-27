import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mami_core/mami_core.dart';

import 'capture.dart';
import 'settings.dart';

/// Eşleştirme durumu. Linux sunucu olur ve QR gösterir; Android tarar,
/// uygulama açıkken birkaç saniyede bir eşitler.
class LinkService extends ChangeNotifier {
  LinkService({
    required this.controller,
    required this.settings,
    required this.captures,
    required this.secret,
    required this.baseFile,
    bool? isHost,
  }) : isHost = isHost ?? Platform.isLinux;

  final AssistantController controller;
  final Settings settings;
  final CaptureService captures;

  /// Bilgisayarda anahtar, telefonda eşleştirme kodu güvenli kasada tutulur.
  final KeyStore secret;
  final File baseFile;
  final bool isHost;

  void Function(String message) onMessage = (_) {};

  LinkServer? _server;
  LinkHost? _host;
  LinkGuest? _guest;
  Timer? _timer;
  String? code; // Bilgisayarda gösterilen QR içeriği.
  bool connected = false;
  String? error;
  final received = <String>[];

  bool get paired => _guest != null;
  bool get hosting => _server != null;
  DateTime? get lastSeen => _host?.lastSeen;

  Future<void> restore() async {
    if (isHost) {
      if (settings.linkEnabled) await startHost();
    } else {
      final saved = await secret.read();
      if (saved.isNotEmpty) await pair(saved);
    }
  }

  // ---------------------------------------------------------- Bilgisayar

  Future<void> startHost({bool newKey = false}) async {
    await stopHost(remember: true);
    try {
      var key = newKey ? '' : await secret.read();
      if (key.isEmpty) {
        key = PairingInfo.newKey();
        await secret.write(key);
      }
      final addresses = await localAddresses();
      if (addresses.isEmpty) {
        throw const LinkException('Yerel ağ adresi bulunamadı.');
      }
      final host = LinkHost(controller.stores,
          onItem: (i) => unawaited(_receive(i)),
          onSynced: () async => controller.onChange());
      final server = LinkServer(key, (r) async {
        final reply = await host.handle(r);
        notifyListeners();
        return reply;
      });
      await server.start();
      _host = host;
      _server = server;
      code = PairingInfo(addresses, server.port, key).encode();
      settings.linkEnabled = true;
      await settings.save();
      error = null;
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
  }

  Future<void> stopHost({bool remember = false}) async {
    await _server?.stop();
    _server = null;
    _host = null;
    code = null;
    if (!remember) {
      settings.linkEnabled = false;
      await settings.save();
    }
    notifyListeners();
  }

  static Future<List<String>> localAddresses() async {
    final virtual = RegExp(r'^(docker|br-|veth|virbr|vmnet|lo)');
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return [
      for (final i in list)
        if (!virtual.hasMatch(i.name))
          for (final a in i.addresses)
            if (!a.isLoopback) a.address
    ];
  }

  // ---------------------------------------------------------- Telefon

  Future<void> pair(String text) async {
    try {
      final info = PairingInfo.parse(text);
      _guest = LinkGuest(controller.stores, LinkClient(info), baseFile);
      await secret.write(text.trim());
      controller.remote = sendAction;
      _timer?.cancel();
      _timer =
          Timer.periodic(const Duration(seconds: 6), (_) => unawaited(sync()));
      await sync();
    } catch (e) {
      error = '$e';
      notifyListeners();
    }
  }

  Future<void> unpair() async {
    _timer?.cancel();
    _guest = null;
    controller.remote = null;
    connected = false;
    error = null;
    await secret.write('');
    if (await baseFile.exists()) await baseFile.delete();
    notifyListeners();
  }

  bool _syncing = false;

  /// Başarılıysa true. Zamanlayıcı çağrıları üst üste binmez.
  Future<bool> sync([List<Map<String, Object?>> items = const []]) async {
    final guest = _guest;
    if (guest == null || (items.isEmpty && _syncing)) return false;
    _syncing = true;
    try {
      final before = {for (final r in controller.stores.reminders.items) r.id: r};
      final incoming = await guest.sync(items);
      await _reschedule(before);
      for (final i in incoming) {
        await _receive(i);
      }
      connected = true;
      error = null;
      return true;
    } catch (e) {
      connected = false;
      error = '$e';
      return false;
    } finally {
      _syncing = false;
      controller.onChange();
      notifyListeners();
    }
  }

  /// Bilgisayardan gelen/silinen hatırlatıcılar için bildirimleri günceller.
  Future<void> _reschedule(Map<String, Reminder> before) async {
    final after = {for (final r in controller.stores.reminders.items) r.id: r};
    try {
      for (final r in after.values) {
        if (!before.containsKey(r.id) && r.at.isAfter(controller.now())) {
          await controller.scheduler.schedule(r);
        }
      }
      for (final r in before.values) {
        if (!after.containsKey(r.id)) await controller.scheduler.cancel(r);
      }
    } catch (_) {
      // Bildirim izni yoksa uygulama içi uyarı yine çalışır.
    }
  }

  // ---------------------------------------------------------- Gönderme

  Future<String> _send(Map<String, Object?> item) async {
    if (isHost) {
      if (_host == null) return 'Önce eşleştirmeyi açın.';
      _host!.outbox.add(item);
      return 'Telefona gönderilmek üzere sıraya alındı.';
    }
    if (_guest == null) return 'Eşleşmiş bir bilgisayar yok.';
    return await sync([item])
        ? 'Bilgisayara gönderildi.'
        : error ?? 'Gönderilemedi.';
  }

  Future<String> sendText(String text) =>
      _send({'type': 'text', 'value': text});

  Future<String> sendAction(DeviceAction a) async {
    final result =
        await _send({'type': 'action', 'action': a.type.name, 'value': a.value});
    return result == 'Bilgisayara gönderildi.'
        ? 'Bilgisayara gönderildi; bilgisayarda onay istenecek.'
        : result;
  }

  Future<String> sendFile(Attachment a) async => _send({
        'type': 'file',
        'name': a.name,
        'data': base64Encode(await File(a.path).readAsBytes()),
      });

  Future<void> _receive(Map<String, dynamic> item) async {
    try {
      switch (item['type']) {
        case 'text':
          received.insert(0, '${item['value']}');
          onMessage('Diğer cihazdan: ${item['value']}');
        case 'file':
          final file = await captures.saveBytes(
              '${item['name']}', base64Decode('${item['data']}'));
          onMessage('Dosya alındı: ${file.name} (Dosyalar bölümünde)');
        case 'action':
          // Yalnızca bilgisayar komut kabul eder; onay penceresi açılır.
          final type = ActionType.values.asNameMap()[item['action']];
          if (!isHost || type == null) return;
          unawaited(controller
              .performAction(DeviceAction(type, '${item['value']}'))
              .then(onMessage));
      }
    } catch (e) {
      onMessage('$e');
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_server?.stop());
    super.dispose();
  }
}
