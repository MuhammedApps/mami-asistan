import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../services/backup_files.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'chat.dart' show copyToClipboard;
import 'lists.dart';

Widget _disabled(String title) => MamiPage(title: title, children: [
      emptyNote('Bu modül kapalı. Ayarlar ekranından açabilirsiniz.')
    ]);

Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: TextStyle(color: MamiColors.muted)));

Widget _busy(String text) => Row(children: [
      const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2)),
      const SizedBox(width: 10),
      Expanded(child: Text(text)),
    ]);

Widget _error(String? text) => text == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text, style: const TextStyle(color: Colors.orange)));

// ---------------------------------------------------------------- Görev Merkezi

class MissionScreen extends StatefulWidget {
  const MissionScreen({super.key});
  @override
  State<MissionScreen> createState() => _MissionScreenState();
}

class _MissionScreenState extends State<MissionScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.mission) return _disabled('Görev Merkezi');
    final m = app.studio.mission;
    final running = m?.running ?? false;
    return MamiPage(title: 'Görev Merkezi', children: [
      _note('Karmaşık isteği alt görevlere böler ve sırayla Gemini\'ye yaptırır. '
          'En çok 6 istek harcar; ücretsiz kotadan düşer. Araştırma görevleri '
          'açık kaynaklardan özet alır; dosyalara erişmez.'),
      TextField(
          controller: _text,
          minLines: 2,
          maxLines: 5,
          enabled: !running,
          decoration: const InputDecoration(labelText: 'Ne yapılsın?')),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: running
            ? OutlinedButton(
                onPressed: m!.cancel, child: const Text('İptal et'))
            : FilledButton(
                onPressed: () => app.startMission(_text.text),
                child: const Text('Başlat')),
      ),
      if (m != null) ...[
        const SizedBox(height: 8),
        Text('Sağlayıcı: Google Gemini · İstek: ${m.calls}/${m.maxCalls}'),
        if (running) const LinearProgressIndicator(),
        for (final t in m.tasks)
          Card(
              child: ExpansionTile(
            title: Text(t.title),
            subtitle: Text('${t.kind} · ${t.state.label}'),
            childrenPadding: const EdgeInsets.all(12),
            children: [SelectableText(t.result.isEmpty ? '—' : t.result)],
          )),
        _error(m.error.isEmpty ? null : m.error),
        if (m.result.isNotEmpty) ...[
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: () => copyToClipboard(m.result),
                  child: const Text('Kopyala'))),
          SelectableText(m.result),
        ],
      ],
    ]);
  }
}

// ---------------------------------------------------------------- Ekran Koçu

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});
  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  final _goal = TextEditingController();

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.coach) return _disabled('Ekran Koçu');
    final s = app.studio;
    return MamiPage(title: 'Ekran Koçu', children: [
      _note(Platform.isAndroid
          ? 'Ekran görüntüsünü galeriden seçin; görüntü Gemini\'ye gönderilir '
              've adım adım anlatılır. MAMI hiçbir yere tıklamaz.'
          : 'Düğmeye bastıktan 3 saniye sonra ekran görüntüsü alınır ve '
              'Gemini\'ye gönderilir. MAMI hiçbir yere tıklamaz.'),
      TextField(
          controller: _goal,
          decoration:
              const InputDecoration(labelText: 'Ne yapmak istiyorsunuz?')),
      const SizedBox(height: 8),
      s.coachBusy
          ? _busy('Ekran inceleniyor…')
          : Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                  icon: const Icon(Icons.screenshot_monitor),
                  onPressed: () => app.coach(_goal.text),
                  label: Text(
                      Platform.isAndroid ? 'Görüntü seç' : 'Ekranı incele'))),
      _error(s.coachError),
      if (s.shot != null) ...[
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = w * s.shotSize.height / s.shotSize.width;
          return SizedBox(
            width: w,
            height: h,
            child: Stack(children: [
              Positioned.fill(child: Image.memory(s.shot!, fit: BoxFit.fill)),
              for (final (i, step) in s.steps.indexed)
                if (step.box case final b?)
                  Positioned(
                    top: b[0] / 1000 * h,
                    left: b[1] / 1000 * w,
                    height: (b[2] - b[0]) / 1000 * h,
                    width: (b[3] - b[1]) / 1000 * w,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          border: Border.all(color: Colors.orange, width: 2)),
                      child: Align(
                          alignment: Alignment.topLeft,
                          child: Container(
                              color: Colors.orange,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: Text('${i + 1}',
                                  style: const TextStyle(
                                      fontSize: 11, color: Colors.black)))),
                    ),
                  ),
            ]),
          );
        }),
        _note('İşaretler yaklaşıktır. Görüntü yalnızca bellekte tutulur.'),
        for (final (i, step) in s.steps.indexed)
          ListTile(
              dense: true,
              leading: CircleAvatar(radius: 12, child: Text('${i + 1}')),
              title: Text(step.text)),
        Row(children: [
          TextButton(
              onPressed: app.clearCoach, child: const Text('Görüntüyü sil')),
          TextButton(
              onPressed: () async {
                if (await app.shareCoachShot()) app.toast('Kaydedildi.');
              },
              child: const Text('Kaydet / paylaş')),
        ]),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- Kod Atölyesi

class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key});
  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  final _repo = TextEditingController();
  final _path = TextEditingController();
  final _change = TextEditingController();

  @override
  void dispose() {
    for (final c in [_repo, _path, _change]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.codeShop) return _disabled('Kod Atölyesi');
    final s = app.studio;
    return MamiPage(title: 'Kod Atölyesi', children: [
      _note('Herkese açık depoyu okur. Onayınızla ve kendi anahtarınızla yeni '
          'bir dalda PR açar; varsayılan dala yazmaz, birleştirmez. Testleri '
          'deponun kendi GitHub Actions kurulumu çalıştırır.'),
      TextField(
          controller: _repo,
          decoration:
              const InputDecoration(labelText: 'Depo (sahip/ad veya bağlantı)')),
      const SizedBox(height: 8),
      if (s.codeBusy)
        _busy('Çalışıyor…')
      else
        Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
                onPressed: () => app.inspectRepo(_repo.text),
                child: const Text('İncele'))),
      _error(s.codeError),
      if (s.repo != null) ...[
        const SizedBox(height: 8),
        Text('Son otomatik testler (GitHub Actions):\n${s.repo!.ci}'),
        const SizedBox(height: 8),
        SelectableText(s.repoReport),
        const Divider(),
        TextField(
            controller: _path,
            decoration: const InputDecoration(
                labelText: 'Değişecek dosya (ör. lib/main.dart)')),
        TextField(
            controller: _change,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'İstenen değişiklik')),
        const SizedBox(height: 8),
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
                onPressed: s.codeBusy
                    ? null
                    : () => app.proposeChange(_path.text, _change.text),
                child: const Text('Öneri hazırla'))),
        if (s.prUrl.isNotEmpty) ...[
          SelectableText('PR: ${s.prUrl}'),
          Text(s.prChecks),
          TextButton(
              onPressed: app.checkPullRequest,
              child: const Text('Test sonucunu yenile')),
        ],
        if (s.diff.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            color: Colors.black,
            child: SelectableText.rich(TextSpan(children: [
              for (final l in s.diff.split('\n'))
                TextSpan(
                    text: '$l\n',
                    style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: l.startsWith('+')
                            ? Colors.greenAccent
                            : l.startsWith('-')
                                ? Colors.redAccent
                                : Colors.white70))
            ])),
          ),
          OverflowBar(children: [
            TextButton(
                onPressed: () =>
                    saveText(s.proposalPath.split('/').last, s.proposal),
                child: const Text('Yeni dosyayı kaydet')),
            TextButton(
                onPressed: () async {
                  final token = await textDialog(context, 'GitHub anahtarı',
                      hint: 'Yalnız bu depoya Contents + Pull requests izni',
                      secret: true);
                  if (token == null) return;
                  await app.githubToken?.write(token);
                  app.toast('Anahtar kaydedildi.');
                },
                child: const Text('GitHub anahtarı ekle')),
            TextButton(
                onPressed: () async {
                  await app.githubToken?.write('');
                  app.toast('Anahtar silindi.');
                },
                child: const Text('Anahtarı sil')),
            FilledButton(
                onPressed: s.codeBusy ? null : app.openPullRequest,
                child: const Text('Dal ve PR aç')),
          ]),
        ],
      ],
    ]);
  }
}

// ---------------------------------------------------------------- İçerik Stüdyosu

class CreatorScreen extends StatefulWidget {
  const CreatorScreen({super.key});
  @override
  State<CreatorScreen> createState() => _CreatorScreenState();
}

class _CreatorScreenState extends State<CreatorScreen> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.creator) return _disabled('İçerik Stüdyosu');
    final s = app.studio;

    Widget field(String label, TextEditingController c, String file,
            [int lines = 3]) =>
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          TextField(
              controller: c,
              minLines: 1,
              maxLines: lines,
              decoration: InputDecoration(labelText: label)),
          TextButton(
              onPressed: () => saveText(file, c.text),
              child: Text('$file olarak kaydet')),
        ]);

    return MamiPage(title: 'İçerik Stüdyosu', children: [
      _note('Ses veya video dosyası (en çok 100 MB) Gemini\'ye gönderilir. '
          'Yazılar ve süreler taslaktır, kontrol edin. Kaynak dosya '
          'değiştirilmez; video kurgusu yoktur.'),
      s.creatorBusy
          ? _busy('Yazıya dökülüyor…')
          : Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                  icon: const Icon(Icons.movie_outlined),
                  onPressed: app.transcribeMedia,
                  label: const Text('Dosya seç'))),
      _error(s.creatorError),
      if (s.srt.text.isNotEmpty) ...[
        field('Başlık', s.title, 'baslik.txt'),
        field('Açıklama', s.description, 'aciklama.txt', 6),
        field('Bölümler', s.chapters, 'bolumler.txt', 8),
        field('Altyazı (SRT)', s.srt, 'altyazi.srt', 12),
        field('Altyazı (VTT)', s.vtt, 'altyazi.vtt', 12),
      ],
    ]);
  }
}
