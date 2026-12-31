/// Telefon ↔ bilgisayar bağlantısı. Bilgisayar yerel ağda küçük bir sunucu
/// açar; telefon QR koddaki anahtarla bağlanır. Her istek ve yanıt AES-256-GCM
/// ile şifrelidir; anahtarı bilmeyen okuyamaz ve istek üretemez.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'history.dart';
import 'models.dart';
import 'stores.dart';
import 'wake_pc.dart';

const linkPort = 47821;
const _maxBody = 22 * 1024 * 1024;
const _maxSkew = Duration(minutes: 5);

class LinkException implements Exception {
  const LinkException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// QR kodun içeriği.
class PairingInfo {
  const PairingInfo(this.hosts, this.port, this.key, {this.macs = const []});

  /// Bilgisayarı uyandırmak için ağ kartı adresleri.
  final List<String> macs;
  final List<String> hosts;
  final int port;
  final String key; // base64url, 32 bayt

  static String newKey() {
    final r = Random.secure();
    return base64UrlEncode(List.generate(32, (_) => r.nextInt(256)));
  }

  String encode() => Uri(
      scheme: 'mami',
      host: 'pair',
      queryParameters: {
        'h': hosts.join(','),
        'p': '$port',
        'k': key,
        if (macs.isNotEmpty) 'm': macs.join(','),
      }).toString();

  static PairingInfo parse(String code) {
    const bad = LinkException('Geçersiz eşleştirme kodu.');
    final uri = Uri.tryParse(code.trim());
    if (uri == null || uri.scheme != 'mami' || uri.host != 'pair') throw bad;
    final q = uri.queryParameters;
    final hosts = (q['h'] ?? '')
        .split(',')
        .where((h) => RegExp(r'^[0-9a-fA-F:.]+$').hasMatch(h))
        .toList();
    final port = int.tryParse(q['p'] ?? '');
    final key = q['k'] ?? '';
    try {
      if (base64Url.decode(key).length != 32) throw bad;
    } on FormatException {
      throw bad;
    }
    if (hosts.isEmpty || port == null || port < 1 || port > 65535) throw bad;
    final macs = (q['m'] ?? '').split(',').where(isMac).toList();
    return PairingInfo(hosts, port, key, macs: macs);
  }
}

final _aes = AesGcm.with256bits();

Future<Uint8List> _seal(Object data, String key, String context) async {
  final box = await _aes.encrypt(utf8.encode(jsonEncode(data)),
      secretKey: SecretKey(base64Url.decode(key)), aad: utf8.encode(context));
  return box.concatenation();
}

Future<Map<String, dynamic>> _open(
    Uint8List bytes, String key, String context) async {
  final clear = await _aes.decrypt(
      SecretBox.fromConcatenation(bytes, nonceLength: 12, macLength: 16),
      secretKey: SecretKey(base64Url.decode(key)),
      aad: utf8.encode(context));
  return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
}

String _nonceOf(Uint8List sealed) => base64Encode(sealed.sublist(0, 12));

Future<Uint8List> _readLimited(Stream<List<int>> stream) async {
  final out = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    out.add(chunk);
    if (out.length > _maxBody) throw const LinkException('İstek çok büyük.');
  }
  return out.takeBytes();
}

/// İki cihazın ortak API anahtarı. [at]: son değişiklik zamanı (ms).
class SharedKey {
  const SharedKey(this.value, this.at);
  final String value;
  final int at;

  static const none = SharedKey('', 0);

  Map<String, Object?> toJson() => {'v': value, 'at': at};
  static SharedKey fromJson(Object? j) => j is Map
      ? SharedKey('${j['v'] ?? ''}', (j['at'] as num? ?? 0).toInt())
      : none;

  /// En son değiştirilen kazanır; eşitse [host] (bilgisayar).
  static SharedKey newer(SharedKey host, SharedKey guest) =>
      guest.at > host.at ? guest : host;
}

/// Anahtarı okuma/yazma; iki tarafta da uygulama sağlar.
class KeySync {
  const KeySync(this.read, this.write);
  final Future<SharedKey> Function() read;
  final Future<void> Function(SharedKey key) write;

  Future<void> adopt(SharedKey key) async {
    final mine = await read();
    if (key.at > mine.at && key.value != mine.value) await write(key);
  }
}

class LinkServer {
  LinkServer(this.key, this.handler);
  final String key;
  final Future<Map<String, Object?>> Function(Map<String, dynamic>) handler;
  HttpServer? _server;
  final _seen = <String, DateTime>{};
  Future<void> _queue = Future.value();

  int get port => _server!.port;

  Future<void> start({int port = linkPort, Object? address}) async {
    try {
      _server = await HttpServer.bind(address ?? InternetAddress.anyIPv4, port);
    } on SocketException {
      throw LinkException('$port numaralı bağlantı noktası kullanılamıyor. '
          'MAMI zaten açık olabilir.');
    }
    _server!.listen((r) => unawaited(_handle(r)));
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'POST' || request.uri.path != '/mami') {
        response.statusCode = 404;
        return;
      }
      final body = await _readLimited(request);
      final Map<String, dynamic> data;
      try {
        data = await _open(body, key, 'istek');
      } catch (_) {
        response.statusCode = 403;
        return;
      }
      // Yeniden oynatma koruması: zaman penceresi ve tek kullanımlık nonce.
      final now = DateTime.now();
      final sent = DateTime.fromMillisecondsSinceEpoch(data['t'] as int);
      _seen.removeWhere((_, at) => now.difference(at) > _maxSkew * 2);
      final nonce = _nonceOf(body);
      if (now.difference(sent).abs() > _maxSkew || _seen.containsKey(nonce)) {
        response.statusCode = 409;
        return;
      }
      _seen[nonce] = now;
      // Canlı kamera kareleri eşitleme sırasını beklemez.
      if (data.containsKey('frame')) {
        response.add(await _seal(await handler(data), key, 'yanit:$nonce'));
        return;
      }
      // İstekler sırayla işlenir; eşitleme birbirine karışmaz.
      final done = Completer<Map<String, Object?>>();
      _queue = _queue.then((_) async {
        try {
          done.complete(await handler(data));
        } catch (e) {
          done.completeError(e);
        }
      });
      response.add(await _seal(await done.future, key, 'yanit:$nonce'));
    } catch (_) {
      response.statusCode = 500;
    } finally {
      await response.close().catchError((_) {});
    }
  }
}

class LinkClient {
  LinkClient(this.info,
      {this.timeout = const Duration(seconds: 3), this.discover});
  final PairingInfo info;

  /// Kayıtlı adresler yanıt vermezse (IP değişmişse) aday adresleri bulur.
  final Future<List<String>> Function(int port)? discover;
  final Duration timeout;
  String? _host;

  Future<Map<String, dynamic>> call(Map<String, Object?> data) async {
    final sealed = await _seal(
        {...data, 't': DateTime.now().millisecondsSinceEpoch},
        info.key,
        'istek');
    final tried = <String>{?_host, ...info.hosts};
    var reply = await _tryHosts(tried, sealed);
    if (reply == null && discover != null) {
      final found = (await discover!(info.port))
          .where((h) => !tried.contains(h))
          .toList();
      // Ağdaki başka bir MAMI bizim anahtarımızı çözemez; o adres atlanır.
      reply = await _tryHosts(found, sealed, scanning: true);
    }
    if (reply != null) return reply;
    throw const LinkException('Bilgisayara ulaşılamadı. Bilgisayarda MAMI açık '
        'olmalı ve iki cihaz aynı ağda ya da Tailscale bağlı olmalı.');
  }

  Future<Map<String, dynamic>?> _tryHosts(
      Iterable<String> hosts, Uint8List sealed,
      {bool scanning = false}) async {
    for (final host in hosts) {
      final client = HttpClient()..connectionTimeout = timeout;
      try {
        final request = await client.postUrl(
            Uri(scheme: 'http', host: host, port: info.port, path: '/mami'));
        request.add(sealed);
        final response = await request.close().timeout(timeout * 10);
        if (response.statusCode == 403) {
          if (scanning) continue;
          throw const LinkException(
              'Eşleştirme kodu artık geçerli değil. Yeniden eşleştirin.');
        }
        if (response.statusCode == 409) {
          throw const LinkException(
              'İki cihazın saatleri uyuşmuyor. Saat ayarlarını kontrol edin.');
        }
        if (response.statusCode != 200) {
          throw const LinkException('Bilgisayar isteği işleyemedi.');
        }
        final reply = await _open(await _readLimited(response), info.key,
            'yanit:${_nonceOf(sealed)}');
        _host = host;
        return reply;
      } on LinkException {
        rethrow;
      } catch (_) {
        // Sıradaki adres denenir.
      } finally {
        client.close(force: true);
      }
    }
    return null;
  }
}

/// Aynı /24 ağında [port] bağlantısını kabul eden adresler.
Future<List<String>> scanSubnet(List<String> ownAddresses, int port,
    {Duration timeout = const Duration(milliseconds: 600)}) async {
  final found = <String>[];
  for (final own in ownAddresses) {
    final dot = own.lastIndexOf('.');
    if (dot < 0 || own.startsWith('127.')) continue;
    final prefix = own.substring(0, dot + 1);
    for (var first = 1; first < 255; first += 32) {
      await Future.wait([
        for (var i = first; i < first + 32 && i < 255; i++)
          () async {
            try {
              final socket = await Socket.connect('$prefix$i', port,
                  timeout: timeout);
              socket.destroy();
              found.add('$prefix$i');
            } catch (_) {}
          }()
      ]);
    }
  }
  return found;
}

// ------------------------------------------------------------- Eşitleme

/// Tür → (kimlik → kayıt).
typedef Snapshot = Map<String, Map<String, dynamic>>;

const _kinds = ['tasks', 'reminders', 'memory'];

/// Üç yönlü birleştirme: son eşitlemeden beri yerelde değişmeyen kayıt için
/// karşı taraf (silme dahil), değişen kayıt için yerel kazanır.
Snapshot merge3(Snapshot base, Snapshot local, Snapshot remote) => {
      for (final kind in _kinds)
        kind: () {
          final b = base[kind] ?? const {};
          final l = local[kind] ?? const {};
          final r = remote[kind] ?? const {};
          final out = <String, dynamic>{};
          for (final id in {...l.keys, ...r.keys}) {
            final unchanged = jsonEncode(l[id]) == jsonEncode(b[id]);
            final value = unchanged ? r[id] : l[id];
            if (value != null) out[id] = value;
          }
          return out;
        }()
    };

Snapshot snapshotOf(Stores s) => {
      'tasks': {for (final t in s.tasks.items) t.id: t.toJson()},
      'reminders': {for (final r in s.reminders.items) r.id: r.toJson()},
      'memory': {for (final m in s.memory.items) m.id: m.toJson()},
    };

Snapshot snapshotFromJson(Object? json) => {
      for (final kind in _kinds)
        kind: ((json as Map?)?[kind] as Map?)?.cast<String, dynamic>() ?? {},
    };

Future<void> applySnapshot(Stores s, Snapshot snap) async {
  Future<void> apply<T>(JsonList<T> list, String kind, String Function(T) id,
      T Function(Map<String, dynamic>) from) async {
    final incoming = Map.of(snap[kind] ?? const <String, dynamic>{});
    final next = <T>[];
    // Mevcut sıra korunur, yeniler sona eklenir.
    for (final item in list.items) {
      final json = incoming.remove(id(item));
      if (json != null) next.add(from((json as Map).cast()));
    }
    next.addAll(incoming.values.map((j) => from((j as Map).cast())));
    list.items
      ..clear()
      ..addAll(next);
    await list.save();
  }

  await apply<Task>(s.tasks, 'tasks', (t) => t.id, Task.fromJson);
  await apply<Reminder>(
      s.reminders, 'reminders', (r) => r.id, Reminder.fromJson);
  await apply<MemoryItem>(s.memory, 'memory', (m) => m.id, MemoryItem.fromJson);
}

/// Bir istekte taşınacak sohbetler; büyük geçmiş birkaç turda aktarılır.
List<Map<String, Object?>> _limited(Iterable<Conversation> chats,
    {int max = 3 * 1024 * 1024}) {
  final out = <Map<String, Object?>>[];
  var size = 0;
  for (final c in chats) {
    final json = chatJson(c);
    size += jsonEncode(json).length;
    if (out.isNotEmpty && size > max) break;
    out.add(json);
  }
  return out;
}

/// Bilgisayar tarafı: telefondan gelen isteği işler.
class LinkHost {
  LinkHost(this.stores,
      {required this.onItem,
      required this.onSynced,
      this.keys,
      this.onFrame,
      this.onScreen,
      this.canUnlock});
  final Stores stores;
  final KeySync? keys;

  /// Telefon kamerasından bir kare; boşsa yayın bitti. false: yayını durdur.
  final bool Function(Uint8List jpeg)? onFrame;

  /// Telefondan gelen metin, dosya veya cihaz komutu.
  final void Function(Map<String, dynamic> item) onItem;
  final Future<void> Function() onSynced;

  /// Ekranı kilitler (true) ya da kilidi açar.
  final Future<String> Function(bool lock)? onScreen;
  final bool Function()? canUnlock;
  String? _challenge;
  DateTime _challengeAt = DateTime(0);

  /// Kilit açma iki adımdır: tek kullanımlık soru, ardından yanıtı. Böylece
  /// eski bir istek yeniden gönderilerek kilit açılamaz.
  Future<Map<String, Object?>> _screen(String value) async {
    final act = onScreen;
    if (act == null) return {'result': 'Bu cihazda desteklenmiyor.'};
    if (value == 'lock') return {'result': await act(true)};
    if (!(canUnlock?.call() ?? false)) {
      return {
        'result': 'Bilgisayarda Cihaz Eşleştirme bölümünden "Telefondan kilit '
            'açma" ayarını açın.'
      };
    }
    if (value == 'ask') {
      _challenge = PairingInfo.newKey();
      _challengeAt = DateTime.now();
      return {'challenge': _challenge};
    }
    final valid = value == _challenge &&
        DateTime.now().difference(_challengeAt) < const Duration(seconds: 90);
    _challenge = null;
    return {
      'result': valid ? await act(false) : 'Süre doldu; yeniden deneyin.'
    };
  }

  /// Telefona gönderilmeyi bekleyenler (bir sonraki eşitlemede iletilir).
  final outbox = <Map<String, Object?>>[];
  DateTime? lastSeen;

  Future<Map<String, Object?>> handle(Map<String, dynamic> request) async {
    lastSeen = DateTime.now();
    final screen = request['screen'];
    if (screen is String) return _screen(screen);
    final frame = request['frame'];
    if (frame is String) {
      final accepted = onFrame?.call(base64Decode(frame)) ?? false;
      return {'stop': !accepted};
    }
    // Sohbet aktarımı: telefondaki sohbetleri al, istenenleri ver.
    final chat = request['chat'];
    if (chat is Map) {
      await mergeChats(stores, chat['put'] as List? ?? const []);
      await onSynced();
      final wanted = {...chat['get'] as List? ?? const []};
      return {
        'chats': _limited(
            [for (final c in stores.chats.items) if (wanted.contains(c.id)) c])
      };
    }
    await deleteChats(stores,
        [for (final id in request['deletedChats'] as List? ?? const []) '$id']);
    final merged = merge3(snapshotFromJson(request['base']),
        snapshotFromJson(request['local']), snapshotOf(stores));
    await applySnapshot(stores, merged);
    SharedKey? key;
    final sync = keys;
    if (sync != null) {
      key = SharedKey.newer(
          await sync.read(), SharedKey.fromJson(request['key']));
      await sync.adopt(key);
    }
    for (final item in request['items'] as List? ?? const []) {
      onItem((item as Map).cast<String, dynamic>());
    }
    await onSynced();
    final items = List.of(outbox);
    outbox.clear();
    return {
      'data': merged,
      'items': items,
      'chatDigests': chatDigests(stores),
      'deletedChats': stores.deletedChats.items,
      if (key != null) 'key': key.toJson(),
      'commands': [for (final c in stores.commands.items) c.phrase],
    };
  }
}

/// Telefon tarafı.
class LinkGuest {
  LinkGuest(this.stores, this.client, this.baseFile, {this.keys});
  final KeySync? keys;

  /// Bilgisayardaki özel komut cümleleri (son eşitlemeden).
  List<String> pcCommands = const [];
  final Stores stores;
  final LinkClient client;
  final File baseFile;
  Future<void> _queue = Future.value();

  Future<void> _syncChats(Map<String, dynamic> reply) async {
    final theirs = (reply['chatDigests'] as Map?)?.cast<String, dynamic>();
    if (theirs == null) return;
    await deleteChats(stores,
        [for (final id in reply['deletedChats'] as List? ?? const []) '$id']);
    final mine = chatDigests(stores);
    final differs = {
      for (final id in {...mine.keys, ...theirs.keys})
        if (mine[id] != theirs[id]) id
    };
    if (differs.isEmpty) return;
    final send = _limited(
        [for (final c in stores.chats.items) if (differs.contains(c.id)) c]);
    final answer = await client.call({
      'chat': {'put': send, 'get': differs.toList()}
    });
    await mergeChats(stores, answer['chats'] as List? ?? const []);
  }

  Future<Snapshot> _base() async {
    try {
      final bytes = await baseFile.readAsBytes();
      final vault = stores.memory.vault;
      final text = vault != null && Vault.isSealed(bytes)
          ? await vault.open(bytes, (await vault.key())!)
          : utf8.decode(bytes);
      return snapshotFromJson(jsonDecode(text));
    } catch (_) {
      return snapshotFromJson(null);
    }
  }

  /// Eşitler, [items]'i gönderir ve bilgisayardan gelenleri döndürür.
  Future<List<Map<String, dynamic>>> sync(
      [List<Map<String, Object?>> items = const []]) {
    final result = _queue.then((_) async {
      final sent = snapshotOf(stores);
      // İstek sırasında değişen kayıtlar ayrı bir kopyayla karşılaştırılır.
      final frozen = snapshotFromJson(jsonDecode(jsonEncode(sent)));
      final key = await keys?.read();
      final reply = await client.call({
        'base': await _base(),
        'local': frozen,
        'items': items,
        if (key != null) 'key': key.toJson(),
        'deletedChats': stores.deletedChats.items,
      });
      await keys?.adopt(SharedKey.fromJson(reply['key']));
      pcCommands = [
        for (final c in reply['commands'] as List? ?? const []) '$c'
      ];
      final remote = snapshotFromJson(reply['data']);
      await applySnapshot(
          stores, merge3(frozen, snapshotOf(stores), remote));
      await baseFile.parent.create(recursive: true);
      // Kişisel bilgilerin eşitleme kopyası da şifreli tutulur.
      final vault = stores.memory.vault;
      final secret = await vault?.key();
      await baseFile.writeAsBytes(
          secret == null
              ? utf8.encode(jsonEncode(remote))
              : await vault!.seal(jsonEncode(remote), secret),
          flush: true);
      // Sohbet aktarımı yarıda kalsa da eşitlemenin geri kalanı geçerlidir;
      // sonraki turda yeniden denenir.
      try {
        await _syncChats(reply);
      } catch (_) {}
      return [
        for (final i in reply['items'] as List? ?? const [])
          (i as Map).cast<String, dynamic>()
      ];
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }
}
