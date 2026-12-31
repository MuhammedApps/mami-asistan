import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
    this.keys,
    bool? isHost,
  }) : isHost = isHost ?? Platform.isLinux;

  final AssistantController controller;
  final Settings settings;
  final CaptureService captures;

  /// Bilgisayarda anahtar, telefonda eşleştirme kodu güvenli kasada tutulur.
  final KeyStore secret;
  final File baseFile;
  final bool isHost;

  /// İki cihazın ortak API anahtarı.
  final KeySync? keys;

  /// Bilgisayardan sesli komut yanıtı geldiğinde (telefon).
  void Function(String reply) onReply = (_) {};

  /// Bilgisayarda: telefonun canlı kamera karesi (yayın yoksa null).
  final remoteFrame = ValueNotifier<Uint8List?>(null);
  bool _rejectFrames = false;
  Timer? _frameTimeout;

  /// Bilgisayarda yayın başladığında görüntü penceresi açılır.
  void Function() onRemoteCamera = () {};

  /// Telefonda bilgisayar kamerayı istediğinde.
  void Function() onCameraRequest = () {};

  LinkClient? _frameClient;

  bool _onFrame(Uint8List jpeg) {
    _frameTimeout?.cancel();
    if (jpeg.isEmpty) {
      _rejectFrames = false;
      remoteFrame.value = null;
      return false;
    }
    if (_rejectFrames || !settings.allowCamera) return false;
    final first = remoteFrame.value == null;
    remoteFrame.value = jpeg;
    _frameTimeout =
        Timer(const Duration(seconds: 5), () => remoteFrame.value = null);
    if (first) onRemoteCamera();
    return true;
  }

  /// Görüntü penceresi kapatıldı: yayın sürüyorsa telefona durması söylenir.
  void closeRemoteCamera() {
    _rejectFrames = remoteFrame.value != null;
    remoteFrame.value = null;
  }

  /// Telefondan bir kare yollar. true: sürdür, false: dur, null: ulaşılamadı.
  Future<bool?> sendFrame(Uint8List jpeg) async {
    final client = _frameClient;
    if (client == null) return false;
    try {
      final reply = await client.call({'frame': base64Encode(jpeg)});
      return reply['stop'] != true;
    } catch (_) {
      return null;
    }
  }

  String requestPhoneCamera() {
    if (_host == null) return 'Önce eşleştirmeyi açın.';
    _rejectFrames = false;
    _host!.outbox.add({'type': 'camera'});
    return 'Telefona istek gönderildi. Telefonda MAMI açık olmalı.';
  }

  /// Telefonda: bilgisayarda tanımlı komut cümleleri.
  List<String> get pcCommands => _guest?.pcCommands ?? const [];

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
          keys: keys,
          onFrame: _onFrame,
          onScreen: screen,
          canUnlock: () => settings.allowUnlock,
          onItem: (i) => unawaited(_receive(i)),
          onSynced: () async => controller.historyChanged());
      final server = LinkServer(key, (r) async {
        final reply = await host.handle(r);
        notifyListeners();
        return reply;
      });
      await server.start();
      _host = host;
      _server = server;
      controller.toPhone = (text) async {
        host.outbox.add({'type': 'command', 'value': text});
        return 'Telefona gönderdim: $text. Telefonda MAMI açık olmalı.';
      };
      code = PairingInfo(addresses, server.port, key,
              macs: await localMacs())
          .encode();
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
    controller.toPhone = null;
    code = null;
    if (!remember) {
      settings.linkEnabled = false;
      await settings.save();
    }
    notifyListeners();
  }

  /// Bilgisayarda eşleşmeyi tamamen iptal eder; eski kod artık çalışmaz.
  Future<void> revoke() async {
    await stopHost();
    await secret.write('');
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
      final client = _frameClient = LinkClient(info,
          discover: (port) async => scanSubnet(await localAddresses(), port));
      _guest = LinkGuest(controller.stores, client, baseFile, keys: keys);
      await secret.write(text.trim());
      controller.remote = sendAction;
      controller.wakePc = _unlockPc;
      controller.lockPc = () async {
        try {
          return '${(await client.call({'screen': 'lock'}))['result']}';
        } on LinkException catch (e) {
          return e.message;
        }
      };
      controller.remoteVoice = (text) {
        final forPc = routeToPc(text, pcCommands);
        return forPc == null ? null : sendVoice(forPc);
      };
      _timer?.cancel();
      _timer =
          Timer.periodic(const Duration(seconds: 6), (_) => unawaited(sync()));
      await sync();
    } catch (e) {
      error = '$e';
      notifyListeners();
    }
  }

  static const _biometric = MethodChannel('mami/biometric');

  /// Bilgisayar açıksa parmak iziyle kilidini açar, değilse uyandırmayı dener.
  Future<String> _unlockPc() async {
    final client = _frameClient;
    if (client == null) return 'Eşleşmiş bir bilgisayar yok.';
    final Map<String, dynamic> first;
    try {
      first = await client.call({'screen': 'ask'});
    } on LinkException catch (e) {
      final info = client.info;
      final sent =
          info.macs.isEmpty ? 0 : await sendWake(info.macs, info.hosts);
      return sent == 0
          ? e.message
          : '${e.message} Uyandırma sinyali gönderdim.';
    }
    final challenge = first['challenge'];
    if (challenge is! String) return '${first['result']}';
    try {
      final ok = await _biometric.invokeMethod<bool>('auth') ?? false;
      if (!ok) return 'Parmak izi onaylanmadı; kilit açılmadı.';
    } on PlatformException catch (e) {
      return 'Parmak izi kullanılamadı: ${e.message}';
    }
    try {
      return '${(await client.call({'screen': challenge}))['result']}';
    } on LinkException catch (e) {
      return e.message;
    }
  }

  /// Bilgisayarda oturumun ekranını kilitler ya da kilidini açar.
  static Future<String> screen(bool lock) async {
    try {
      final uid = '${(await Process.run('id', ['-u'])).stdout}'.trim();
      final session = '${(await Process.run('loginctl', [
        'show-user', uid, '-p', 'Display', '--value' //
      ])).stdout}'
          .trim();
      if (session.isEmpty) return 'Masaüstü oturumu bulunamadı.';
      final result = await Process.run(
          'loginctl', [lock ? 'lock-session' : 'unlock-session', session]);
      if (result.exitCode != 0) return 'Ekran komutu başarısız oldu.';
      if (!lock) {
        try {
          await Process.run('kscreen-doctor', ['--dpms', 'on']);
        } on ProcessException {
          // KDE dışı masaüstü: ekran tuşa basınca açılır.
        }
      }
      return lock ? 'Bilgisayar kilitlendi.' : 'Bilgisayarın kilidini açtım.';
    } on ProcessException {
      return 'loginctl bulunamadı.';
    }
  }

  Future<void> unpair() async {
    _timer?.cancel();
    _guest = null;
    _frameClient = null;
    controller.remote = null;
    controller.wakePc = null;
    controller.lockPc = null;
    controller.remoteVoice = null;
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
      controller.historyChanged();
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

  Future<String> sendVoice(String text) async {
    final result = await _send({'type': 'voice', 'value': text});
    return result == 'Bilgisayara gönderildi.'
        ? 'Bilgisayara gönderildi: $text'
        : result;
  }

  Future<String> sendFile(Attachment a) async => _send({
        'type': 'file',
        'name': a.name,
        'data': base64Encode(await captures.read(a.path)),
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
          if (!isHost || type == null || !settings.allowRemote) return;
          unawaited(controller
              .performAction(DeviceAction(type, '${item['value']}'),
                  confirmed: type.direct)
              .then(onMessage));
        case 'camera':
          if (!isHost) onCameraRequest();
        case 'command':
          if (!isHost) unawaited(_phoneCommand('${item['value']}'));
        case 'voice':
          if (isHost) unawaited(_voiceCommand('${item['value']}'));
        case 'reply':
          if (!isHost) onReply('${item['value']}');
      }
    } catch (e) {
      onMessage('$e');
    }
    notifyListeners();
  }

  /// Bilgisayardan istenen telefon işi: yalnızca tanınan cihaz komutları.
  Future<void> _phoneCommand(String text) async {
    final command = parseCommand(text, controller.now());
    final reply = command is DeviceCommand
        ? await controller.performAction(command.action,
            confirmed: command.action.type.direct)
        : 'Telefonda bu komut anlaşılamadı: $text';
    onMessage('Bilgisayardan: $text\n$reply');
    await _send({'type': 'text', 'value': 'Telefon: $reply'});
  }

  /// Telefonda söylenen komutu bilgisayarda yürütür ve sonucu geri yollar.
  Future<void> _voiceCommand(String text) async {
    String reply;
    try {
      reply = await runVoiceCommand(text);
    } catch (e) {
      reply = 'Komut yürütülemedi: $e';
    }
    onMessage('Telefondan: $text\n$reply');
    _host?.outbox.add({'type': 'reply', 'value': reply});
  }

  Future<String> runVoiceCommand(String text) async {
    if (!settings.allowRemote) {
      return 'Bilgisayar ayarlarında telefon komutları kapalı.';
    }
    final custom = matchCommand(text, controller.stores.commands.items);
    if (custom != null) return runShell(custom);
    final said = fixTurkish(text);
    final ask = parseCameraAsk(said);
    if (ask != null && controller.camera != null) {
      return controller.camera!(ask);
    }
    final command = parseCommand(said, controller.now());
    if (command is DeviceCommand) {
      return controller.performAction(command.action,
          confirmed: command.action.type.direct);
    }
    await controller.send(text);
    return controller.current?.messages.last.text ?? '';
  }

  /// Yalnızca bu bilgisayarda tanımlanmış komutlar çalışır.
  static Future<String> runShell(CustomCommand command) async {
    final process = await Process.start('/bin/sh', ['-c', command.run]);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final code =
        await process.exitCode.timeout(const Duration(seconds: 3), onTimeout: () => -999);
    return switch (code) {
      -999 => '"${command.phrase}" başlatıldı.',
      0 => '"${command.phrase}" çalıştırıldı.',
      _ => '"${command.phrase}" hata verdi (kod $code).',
    };
  }

  @override
  void dispose() {
    _timer?.cancel();
    _frameTimeout?.cancel();
    unawaited(_server?.stop());
    super.dispose();
  }
}
