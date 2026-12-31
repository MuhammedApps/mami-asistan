/// Söylenen uygulama adını kurulu uygulamalarla eşleştirir.
library;

/// Büyük/küçük harf, I/ı/İ ve Türkçe harf farklarını yok sayar.
String foldTr(String s) {
  const map = {'ı': 'i', 'ç': 'c', 'ş': 's', 'ğ': 'g', 'ü': 'u', 'ö': 'o'};
  final low = s.replaceAll('İ', 'i').replaceAll('I', 'i').toLowerCase();
  return low.split('').map((c) => map[c] ?? c).join().trim();
}

const _aliases = {
  'tarayici': ['web browser', 'web tarayici', 'firefox', 'chrome', 'chromium'],
  'krom': ['chrome', 'chromium'],
  'dosya yoneticisi': ['dolphin', 'files', 'file manager', 'nautilus', 'nemo'],
  'dosyalar': ['dolphin', 'files', 'nautilus', 'nemo'],
  'terminal': ['konsole', 'terminal'],
  'ucbirim': ['konsole', 'terminal'],
  'hesap makinesi': ['kcalc', 'calculator'],
  'not defteri': ['kate', 'kwrite', 'text editor', 'gedit'],
  'muzik': ['music', 'elisa', 'spotify', 'rhythmbox'],
  'kamera': ['kamoso', 'camera', 'cheese'],
  'ayarlar': ['system settings', 'settings', 'sistem ayarlari'],
};

/// "Firefox'u", "spotifyi", "hesap makinesi uygulamasını" → aranacak adlar.
List<(String, double)> _queries(String spoken) {
  var q = foldTr(spoken)
      .replaceAll(RegExp(r' uygulama(si(ni)?|yi)?$'), '')
      .replaceAll(RegExp(r"['’][a-z]{1,3}\b"), '')
      .replaceAll(RegExp(r' (y?i|y?u)$'), '')
      .trim();
  if (q.isEmpty) return const [];
  return [
    (q, 1.0),
    // Kesme işareti söylenmeden gelen belirtme eki.
    for (final suffix in ['yi', 'yu', 'ni', 'nu', 'i', 'u'])
      if (q.endsWith(suffix) && q.length - suffix.length >= 3)
        (q.substring(0, q.length - suffix.length), 0.9),
    for (final alias in _aliases[q] ?? const <String>[]) (alias, 0.85),
  ];
}

double _match(String q, String label) {
  if (label == q) return 1;
  if (label.replaceAll(' ', '') == q.replaceAll(' ', '')) return 0.96;
  final words = label.split(RegExp(r'[\s\-_.]+'));
  if (label.startsWith('$q ')) return 0.85;
  if (q.split(' ').every(words.contains)) return 0.8;
  if (q.length >= 3 && words.any((w) => w.startsWith(q))) return 0.7;
  if (label.length >= 4 && ' $q '.contains(' $label ')) return 0.6;
  return 0;
}

/// [names]: görünen adlar; [extra]: tür adı, anahtar sözcük, komut adı.
/// 0 eşleşmez demektir.
double appScore(String spoken, Iterable<String> names,
    [Iterable<String> extra = const []]) {
  var best = 0.0;
  for (final (q, weight) in _queries(spoken)) {
    for (final n in names) {
      final s = _match(q, foldTr(n)) * weight;
      if (s > best) best = s;
    }
    for (final n in extra) {
      final s = _match(q, foldTr(n)) * weight * 0.75;
      if (s > best) best = s;
    }
  }
  return best >= 0.4 ? best : 0;
}
