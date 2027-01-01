import 'package:mami_core/mami_core.dart';
import 'package:test/test.dart';

void main() {
  test('küçük tanıma hataları komuta çevrilir', () {
    expect(tidyTranscript('bilgisayar kilitle.'), 'bilgisayarı kilitle');
    expect(tidyTranscript('son gelen mail oku'), 'son gelen maili oku');
    expect(tidyTranscript('ışıkları yak', ['ışıkları yak']), 'ışıkları yak');
  });

  test('zıt komut ve serbest cümle değişmez', () {
    expect(tidyTranscript('bilgisayarı kapat'), 'bilgisayarı kapat');
    expect(tidyTranscript('kamerayı aç'), 'kamerayı aç');
    const free = 'Yarın annemi arayıp doğum gününü kutlamayı hatırlat bana';
    expect(tidyTranscript(free), free);
  });

  test('sessizlikte uydurulan cümle atılır', () {
    expect(tidyTranscript('Altyazı M.K.'), '');
  });
}
