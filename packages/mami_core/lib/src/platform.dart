import 'models.dart';

/// Kullanıcı onayı gerektiren cihaz işlemleri.
enum ActionType {
  openUrl,
  openApp,
  setVolume,
  copyText,
  openSettings,
  setAlarm,
  torch,
  dial,
  sms,
  whatsapp,
  media,
  navigate,
  calendar,
  timer,
  openFile;

  /// Kullanıcının kendi söylediği komutta onay sorulmaz: arama, mesaj ve
  /// takvim yalnızca hazırlanır (son dokunuş kullanıcıda), diğerleri zararsız.
  /// Modelin istediği işlemlerde yine onay alınır.
  bool get direct => index >= ActionType.dial.index;
}

class DeviceAction {
  const DeviceAction(this.type, this.value);
  final ActionType type;
  final String value;

  String get description => switch (type) {
        ActionType.openUrl => 'Şu adresi aç: $value',
        ActionType.openApp => '"$value" uygulamasını aç',
        ActionType.setVolume => 'Ses düzeyini %$value yap',
        ActionType.copyText => 'Panoya kopyala: $value',
        ActionType.openSettings => 'Sistem ayarlarını aç',
        ActionType.setAlarm => '$value için alarm kur',
        ActionType.torch => value == 'on' ? 'Feneri aç' : 'Feneri kapat',
        ActionType.dial => 'Ara: ${value.split('|').first}',
        ActionType.sms => 'SMS hazırla: ${_message()}',
        ActionType.whatsapp => 'WhatsApp mesajı hazırla: ${_message()}',
        ActionType.media => 'Müzik: ${switch (value) {
            'play' => 'devam et',
            'pause' => 'durdur',
            'next' => 'sonraki parça',
            _ => 'önceki parça',
          }}',
        ActionType.navigate => 'Yol tarifi aç: $value',
        ActionType.calendar => 'Takvime ekle: ${value.replaceFirst('\n', ' – ')}',
        ActionType.timer => '$value saniyelik zamanlayıcı kur',
        ActionType.openFile => '"$value" dosyasını aç',
      };

  String _message() {
    final i = value.indexOf('\n');
    final who = (i < 0 ? value : value.substring(0, i)).split('|').first;
    final text = i < 0 ? '' : value.substring(i + 1);
    return text.isEmpty ? who : '$who – "$text"';
  }
}

abstract interface class DeviceControl {
  Set<ActionType> get supported;

  /// İşlemi yapar ve Türkçe sonuç metni döndürür.
  Future<String> run(DeviceAction action);
}

abstract interface class Speaker {
  Future<void> speak(String text);
  Future<void> stop();
}

abstract interface class ReminderScheduler {
  Future<void> schedule(Reminder reminder);
  Future<void> cancel(Reminder reminder);
}
