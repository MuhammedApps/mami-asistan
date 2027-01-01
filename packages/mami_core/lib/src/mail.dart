import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class MailException implements Exception {
  const MailException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef MailHead = ({String from, String subject});

/// Salt okunur IMAP (TLS): gelen kutusundaki okunmamışların gönderen ve
/// konusu. İletiler "okundu" yapılmaz, hiçbir şey silinmez veya gönderilmez.
class MailClient {
  MailClient(this.host, this.user, this.password, {this.port = 993});
  final String host, user, password;
  final int port;

  static String _quote(String s) =>
      '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  Future<({int total, List<MailHead> latest})> unread({int count = 5}) async {
    if (user.contains(RegExp(r'[\r\n]')) ||
        password.contains(RegExp(r'[\r\n]'))) {
      throw const MailException('Mail adresi veya şifre geçersiz.');
    }
    SecureSocket? socket;
    try {
      socket = await SecureSocket.connect(host, port,
          timeout: const Duration(seconds: 8));
      final reader = StreamIterator(socket
          .cast<List<int>>()
          .transform(latin1.decoder)
          .transform(const LineSplitter()));
      var tag = 0;
      Future<String> line() async {
        if (!await reader.moveNext().timeout(const Duration(seconds: 10))) {
          throw const MailException('Mail sunucusu bağlantıyı kapattı.');
        }
        return reader.current;
      }

      Future<List<String>> run(String command) async {
        final id = 'a${++tag}';
        socket!.write('$id $command\r\n');
        final out = <String>[];
        while (true) {
          final l = await line();
          if (l.startsWith('$id ')) {
            if (!l.startsWith('$id OK')) {
              throw MailException(command.startsWith('LOGIN')
                  ? 'Mail girişi reddedildi. Gmail için "uygulama şifresi" '
                      'gerekir.'
                  : 'Mail sunucusu isteği reddetti.');
            }
            return out;
          }
          out.add(l);
        }
      }

      await line();
      await run('LOGIN ${_quote(user)} ${_quote(password)}');
      await run('EXAMINE INBOX');
      final ids = [
        for (final l in await run('SEARCH UNSEEN'))
          if (l.startsWith('* SEARCH'))
            ...l.substring(8).trim().split(' ').where((s) => s.isNotEmpty)
      ];
      final latest = <MailHead>[];
      for (final id in ids.reversed.take(count)) {
        latest.add(parseHead(await run(
            'FETCH $id (BODY.PEEK[HEADER.FIELDS (FROM SUBJECT)])')));
      }
      socket.write('a${++tag} LOGOUT\r\n');
      return (total: ids.length, latest: latest);
    } on MailException {
      rethrow;
    } catch (_) {
      throw const MailException('Mail sunucusuna bağlanılamadı.');
    } finally {
      socket?.destroy();
    }
  }

  static MailHead parseHead(List<String> lines) {
    // Katlanan başlık satırları birleştirilir.
    final headers = <String>[];
    for (final l in lines) {
      if ((l.startsWith(' ') || l.startsWith('\t')) && headers.isNotEmpty) {
        headers.last += ' ${l.trim()}';
      } else {
        headers.add(l);
      }
    }
    String value(String name) {
      for (final h in headers) {
        if (h.toLowerCase().startsWith('$name:')) {
          return decodeWords(h.substring(name.length + 1).trim());
        }
      }
      return '';
    }

    final from = value('from');
    final name = from.replaceFirst(RegExp(r'\s*<[^>]*>$'), '')
        .replaceAll('"', '')
        .trim();
    final subject = value('subject');
    return (
      from: name.isEmpty ? from : name,
      subject: subject.isEmpty ? '(konusuz)' : subject
    );
  }

  /// RFC 2047: =?UTF-8?B?…?= ve =?…?Q?…?= sözcükleri.
  static String decodeWords(String s) => s
      .replaceAll(RegExp(r'\?=\s+=\?'), '?==?')
      .replaceAllMapped(RegExp(r'=\?([^?]+)\?([bBqQ])\?([^?]*)\?='), (m) {
        try {
          final bytes = m[2]!.toUpperCase() == 'B'
              ? base64.decode(base64.normalize(m[3]!))
              : _quoted(m[3]!);
          final charset = m[1]!.toLowerCase();
          return charset.startsWith('utf')
              ? utf8.decode(bytes, allowMalformed: true)
              : latin1.decode(bytes);
        } catch (_) {
          return m[0]!;
        }
      });

  static Uint8List _quoted(String s) {
    final out = <int>[];
    for (var i = 0; i < s.length; i++) {
      if (s[i] == '=' && i + 2 < s.length) {
        out.add(int.parse(s.substring(i + 1, i + 3), radix: 16));
        i += 2;
      } else {
        out.add(s[i] == '_' ? 32 : s.codeUnitAt(i));
      }
    }
    return Uint8List.fromList(out);
  }
}
