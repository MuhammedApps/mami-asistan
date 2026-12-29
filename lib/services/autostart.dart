import 'dart:io';

/// Linux: oturum açılınca uygulamayı başlatan .desktop dosyası.
File _entry() => File(
    '${Platform.environment['HOME']}/.config/autostart/mami-asistan.desktop');

bool autostartEnabled() => _entry().existsSync();

void setAutostart(bool value) {
  final file = _entry();
  if (!value) {
    if (file.existsSync()) file.deleteSync();
    return;
  }
  file.parent.createSync(recursive: true);
  file.writeAsStringSync('[Desktop Entry]\nType=Application\n'
      'Name=MAMI Asistan\nExec="${Platform.resolvedExecutable}"\n');
}
