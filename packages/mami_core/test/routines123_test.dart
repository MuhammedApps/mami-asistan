import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final now = DateTime(2027, 1, 4, 9, 3); // Pazartesi

  test('onaylanmayan ya da değiştirilen otomasyon çalışmaz', () {
    final r = Routine(
        id: '1',
        name: 'Sabah',
        steps: ['görev ekle: su iç'],
        trigger: TriggerType.daily,
        value: '09:00',
        enabled: true);
    expect(r.due(now), isFalse);
    r.approved = r.signature;
    expect(r.due(now), isTrue);
    expect(r.due(now.add(const Duration(hours: 3))), isFalse);
    expect(r.nextRun(now), DateTime(2027, 1, 5, 9));
    r.steps = ['başka adım'];
    expect(r.active, isFalse);
    expect(Routine.fromJson(r.toJson()).signature, r.signature);
  });

  test('etkili adımlar onay ister', () {
    expect(analyzeStep('görev ekle: rapor', now).safe, isTrue);
    expect(analyzeStep('saat kaç', now).safe, isTrue);
    expect(analyzeStep('bana bir şiir yaz', now).safe, isFalse);
  });

  test('çalıştırma kaydı tutulur ve eklenen görev geri alınır', () async {
    final h = await Harness.create(key: '');
    addTearDown(h.dispose);
    final r = Routine(id: '1', name: 'x', steps: ['görev ekle: deneme']);
    h.stores.routines.items.add(r);
    await h.controller.runRoutine(r);
    expect(h.stores.tasks.items, hasLength(1));
    expect(r.history.single.created, hasLength(1));
    await h.controller.undoRun(r.history.single);
    expect(h.stores.tasks.items, isEmpty);
  });
}
