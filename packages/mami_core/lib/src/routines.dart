/// Trigger Lab (otomasyon) ve Skill Factory (yetenek). İkisi de yalnızca
/// asistan komutu olan adımlardan oluşur; kod çalıştırmaz.
library;

import 'offline.dart';
import 'voice_commands.dart';
import 'turkish.dart';

enum TriggerType {
  manual('Elle'),
  phrase('Şu cümleyi söyleyince'),
  daily('Her gün saatinde'),
  start('Uygulama açılınca');

  const TriggerType(this.label);
  final String label;
}

class StepInfo {
  const StepInfo(this.permission, this.safe);
  final String permission;

  /// Güvenli adım: yalnız okur ya da geri alınabilir kayıt ekler.
  final bool safe;
}

StepInfo analyzeStep(String step, DateTime now) =>
    switch (parseCommand(fixTurkish(step.trim()), now)) {
      SmallTalkCommand() ||
      TimeCommand() ||
      DateCommand() ||
      CalculateCommand() =>
        const StepInfo('Yalnızca yanıt verir', true),
      AddTaskCommand() ||
      ListTasksCommand() =>
        const StepInfo('Görevler', true),
      AddReminderCommand() ||
      ListRemindersCommand() =>
        const StepInfo('Hatırlatıcılar', true),
      RememberCommand() => const StepInfo('Hafıza', true),
      WeatherCommand() => const StepInfo('Ağ: hava durumu', true),
      DeviceCommand() => const StepInfo('Sistem: cihaz işlemi', false),
      RemoteCommand() => const StepInfo('Sistem: bilgisayar işlemi', false),
      PrintCommand() => const StepInfo('Yazıcı', false),
      MailCommand() => const StepInfo('E-posta okuma', false),
      ReadNotificationsCommand() => const StepInfo('Bildirimler', false),
      null => const StepInfo(
          'Yapay zekâ ve internet (model araç kullanabilir)', false),
      _ => const StepInfo('Diğer asistan komutu', false),
    };

class RunRecord {
  RunRecord(this.time, this.result, [this.created = const []]);
  final DateTime time;
  final String result;

  /// Bu çalıştırmanın eklediği kayıtlar ("task:id"); geri alınabilir.
  List<String> created;

  Map<String, Object?> toJson() => {
        'time': time.toIso8601String(),
        'result': result,
        'created': created
      };
  factory RunRecord.fromJson(Map<String, dynamic> j) => RunRecord(
      DateTime.parse(j['time'] as String),
      j['result'] as String,
      [...(j['created'] as List? ?? const []).cast<String>()]);
}

class Routine {
  Routine(
      {required this.id,
      required this.name,
      required this.steps,
      this.description = '',
      this.skill = false,
      this.trigger = TriggerType.manual,
      this.value = '',
      this.weekdaysOnly = false,
      this.enabled = false,
      this.approved = '',
      this.lastDay = '',
      List<RunRecord>? history})
      : history = history ?? [];

  final String id;
  String name;
  String description;
  List<String> steps;

  /// true: Skill Factory yeteneği; false: otomasyon.
  final bool skill;
  TriggerType trigger;

  /// Cümle ya da "SS:dd".
  String value;
  bool weekdaysOnly;
  bool enabled;
  String approved;
  String lastDay;
  final List<RunRecord> history;

  /// Onaydan sonra değişiklik yapılırsa imza tutmaz.
  String get signature =>
      '${trigger.name}|$value|$weekdaysOnly|${steps.join('\u0001')}';
  bool get active => enabled && approved == signature;

  bool needsApproval(DateTime now) =>
      steps.any((s) => !analyzeStep(s, now).safe);
  Set<String> permissions(DateTime now) =>
      {for (final s in steps) analyzeStep(s, now).permission};

  bool matches(String said) =>
      active &&
      trigger == TriggerType.phrase &&
      value.trim().isNotEmpty &&
      _plain(said) == _plain(value);

  /// Günlük tetik: saati gelmiş ve bugün çalışmamış. Saatten 2 saatten fazla
  /// geçtiyse o gün atlanır.
  bool due(DateTime now) {
    if (!active || trigger != TriggerType.daily) return false;
    if (weekdaysOnly && now.weekday > DateTime.friday) return false;
    final m = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(value.trim());
    if (m == null || lastDay == dayOf(now)) return false;
    final at = DateTime(
        now.year, now.month, now.day, int.parse(m[1]!), int.parse(m[2]!));
    final late = now.difference(at);
    return !late.isNegative && late.inMinutes < 120;
  }

  /// Uygulama kapalıyken hatırlatmak için bir sonraki çalışma zamanı.
  DateTime? nextRun(DateTime now) {
    if (!active || trigger != TriggerType.daily) return null;
    final m = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(value.trim());
    if (m == null) return null;
    for (var d = 0; d < 8; d++) {
      final at = DateTime(now.year, now.month, now.day + d, int.parse(m[1]!),
          int.parse(m[2]!));
      if (at.isAfter(now) &&
          !(weekdaysOnly && at.weekday > DateTime.friday) &&
          lastDay != dayOf(at)) {
        return at;
      }
    }
    return null;
  }

  void record(RunRecord r) {
    history.insert(0, r);
    if (history.length > 10) history.removeLast();
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'steps': steps,
        'skill': skill,
        'trigger': trigger.name,
        'value': value,
        'weekdays': weekdaysOnly,
        'enabled': enabled,
        'approved': approved,
        'lastDay': lastDay,
        'history': [for (final h in history) h.toJson()],
      };

  factory Routine.fromJson(Map<String, dynamic> j) => Routine(
        id: j['id'] as String,
        name: j['name'] as String,
        description: j['description'] as String? ?? '',
        steps: [...(j['steps'] as List).cast<String>()],
        skill: j['skill'] == true,
        trigger: TriggerType.values.byName(j['trigger'] as String),
        value: j['value'] as String? ?? '',
        weekdaysOnly: j['weekdays'] == true,
        enabled: j['enabled'] == true,
        approved: j['approved'] as String? ?? '',
        lastDay: j['lastDay'] as String? ?? '',
        history: [
          for (final h in (j['history'] as List? ?? const []))
            RunRecord.fromJson(h as Map<String, dynamic>)
        ],
      );
}

String dayOf(DateTime d) => '${d.year}-${d.month}-${d.day}';

String _plain(String s) =>
    trLower(s).replaceAll(RegExp(r'[^a-zçğıöşü0-9]+'), ' ').trim();
