import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  test('görev merkezi sırayla çalışır, çağrı sayısı sınırlıdır', () async {
    var n = 0;
    final m = Mission('iş', (p) async {
      n++;
      return n == 1
          ? '```json\n[{"tur":"planlama","baslik":"a"},{"tur":"kod","baslik":"b"}]\n```'
          : 'sonuç $n';
    });
    await m.run();
    expect(m.tasks.map((t) => t.state), everyElement(TaskState.done));
    expect(m.result, 'sonuç 4');
    expect(m.calls, 4);
  });

  test('iptal sonrası yeni istek gönderilmez', () async {
    late Mission m;
    m = Mission('iş', (p) async {
      m.cancel();
      return '[{"tur":"kod","baslik":"a"}]';
    });
    await m.run();
    expect(m.calls, 1);
    expect(m.result, isEmpty);
  });

  test('altyazı ve koç adımları', () {
    final t = parseTranscript('{"segmentler":[{"bas":1.5,"bit":3661,'
        '"konusan":"Kişi 1","metin":"Merhaba"}],"baslik":"B",'
        '"bolumler":[{"bas":65,"ad":"Giriş"}]}');
    expect(toSrt(t.segments), contains('00:00:01,500 --> 01:01:01,000'));
    expect(toVtt(t.segments), startsWith('WEBVTT'));
    expect(t.chapters, '00:01:05 Giriş');
    final steps = parseCoach('[{"adim":"tıkla","kutu":[1,2,3,4]},{"adim":"x","kutu":[5]}]');
    expect(steps.first.box, [1, 2, 3, 4]);
    expect(steps.last.box, isNull);
  });

  test('satır farkı ve depo adı', () {
    expect(lineDiff('a\nb\nc', 'a\nB\nc'), ' a\n-b\n+B\n c');
    expect(lineDiff('a', 'a'), isEmpty);
    expect(parseRepo('https://github.com/x/y.git'), ('x', 'y'));
    expect(parseRepo('../..'), isNull);
  });
}
