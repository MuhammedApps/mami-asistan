import 'models.dart';

/// Kullanıcı onayı gerektiren cihaz işlemleri.
enum ActionType { openUrl, openApp, setVolume, copyText, openSettings, setAlarm, torch }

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
      };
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
