import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'chat.dart' show copyToClipboard;
import 'lists.dart';

// ---------------------------------------------------------------- Projeler

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});
  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  Future<void> _save(AppState app) async {
    await app.stores.projects.save();
    if (mounted) setState(() {});
  }

  Future<String?> _pick(String title, Map<String, String> options) =>
      showDialog<String>(
          context: context,
          builder: (d) => SimpleDialog(title: Text(title), children: [
                if (options.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Eklenecek kayıt yok.')),
                for (final e in options.entries)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(d, e.key),
                      child: Text(e.value)),
              ]));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final projects = app.stores.projects.items;
    final tasks = {for (final t in app.stores.tasks.items) t.id: t};
    final chats = {for (final c in app.stores.chats.items) c.id: c};
    return MamiPage(
      title: 'Proje Merkezi',
      fab: FloatingActionButton(
          tooltip: 'Proje ekle',
          onPressed: () async {
            final name = await textDialog(context, 'Proje adı');
            if (name == null) return;
            projects.add(Project(id: newId(), name: name));
            await _save(app);
          },
          child: const Icon(Icons.add)),
      children: [
        if (projects.isEmpty) emptyNote('Henüz proje yok. + ile ekleyin.'),
        for (final p in projects)
          gap(Card(
            child: Builder(builder: (context) {
              final mine = [
                for (final id in p.taskIds)
                  if (tasks[id] != null) tasks[id]!
              ];
              final progress = mine.isEmpty
                  ? 0.0
                  : mine.fold(0, (a, t) => a + t.progress) / mine.length / 100;
              return ExpansionTile(
                title: Text(p.name),
                subtitle: Text(mine.isEmpty
                    ? 'Görev yok'
                    : '${mine.length} görev · %${(progress * 100).round()}'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: progress),
                  if (p.description.isNotEmpty) Text(p.description),
                  if (p.repo.isNotEmpty) Text('Depo: ${p.repo}'),
                  for (final t in mine)
                    ListTile(
                        dense: true,
                        leading: Icon(t.done
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked),
                        title: Text(t.title),
                        onTap: () => app.go(Section.tasks)),
                  for (final id in p.chatIds)
                    if (chats[id] case final chat?)
                      ListTile(
                          dense: true,
                          leading: const Icon(Icons.chat_bubble_outline),
                          title: Text(chat.title),
                          onTap: () {
                            app.controller.openConversation(chat);
                            app.go(Section.chat);
                          }),
                  OverflowBar(children: [
                    TextButton(
                        onPressed: () async {
                          final id = await _pick('Görev ekle', {
                            for (final t in tasks.values)
                              if (!p.taskIds.contains(t.id)) t.id: t.title
                          });
                          if (id == null) return;
                          p.taskIds.add(id);
                          await _save(app);
                        },
                        child: const Text('Görev bağla')),
                    TextButton(
                        onPressed: () async {
                          final id = await _pick('Sohbet ekle', {
                            for (final c in chats.values.take(20))
                              if (!p.chatIds.contains(c.id)) c.id: c.title
                          });
                          if (id == null) return;
                          p.chatIds.add(id);
                          await _save(app);
                        },
                        child: const Text('Sohbet bağla')),
                    TextButton(
                        onPressed: () async {
                          final text = await textDialog(context, 'Açıklama',
                              initial: p.description);
                          if (text == null) return;
                          p.description = text;
                          await _save(app);
                        },
                        child: const Text('Açıklama')),
                    TextButton(
                        onPressed: () async {
                          final text = await textDialog(
                              context, 'GitHub deposu (sahip/ad)',
                              initial: p.repo);
                          if (text == null) return;
                          p.repo = text;
                          await _save(app);
                        },
                        child: const Text('Depo')),
                    TextButton(
                        onPressed: () async {
                          if (!await confirmDialog(context, 'Proje silinsin mi?',
                              'Görevler ve sohbetler silinmez.',
                              ok: 'Sil')) {
                            return;
                          }
                          projects.remove(p);
                          await _save(app);
                        },
                        child: const Text('Sil')),
                  ]),
                ],
              );
            }),
          )),
      ],
    );
  }
}

// ---------------------------------------------------------------- E-posta

class EmailScreen extends StatefulWidget {
  const EmailScreen({super.key});
  @override
  State<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends State<EmailScreen> {
  final _to = TextEditingController();
  final _about = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_to, _about, _subject, _body]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _draft(AppState app) async {
    final about = _about.text.trim();
    if (about.isEmpty) return;
    setState(() => _busy = true);
    try {
      // Alıcı adresi modele gönderilmez.
      final answer = await app.controller.ask(
          'Şu istek için Türkçe bir e-posta taslağı yaz: $about\n$emailFormat');
      if (answer != 'Gönderilmedi.') {
        final mail = parseEmail(answer);
        _subject.text = mail.subject;
        _body.text = mail.body;
      }
    } catch (e) {
      app.toast('Taslak hazırlanamadı: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    Widget field(TextEditingController c, String label, [int lines = 1]) =>
        gap(TextField(
            controller: c,
            minLines: 1,
            maxLines: lines,
            decoration: InputDecoration(labelText: label)));
    return MamiPage(title: 'E-posta taslağı', children: [
      Text('MAMI e-postayı göndermez; e-posta uygulamanızda taslak açar.',
          style: TextStyle(color: MamiColors.muted)),
      const SizedBox(height: 10),
      field(_to, 'Kime (adres)'),
      field(_about, 'Ne yazılsın?', 4),
      Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
              onPressed: _busy ? null : () => _draft(app),
              child: Text(_busy ? 'Hazırlanıyor…' : 'Taslak hazırla'))),
      const SizedBox(height: 10),
      field(_subject, 'Konu', 2),
      field(_body, 'Metin', 14),
      OverflowBar(children: [
        TextButton(
            onPressed: () async {
              try {
                if (!await launchUrl(
                    mailtoUri(_to.text, _subject.text, _body.text))) {
                  app.toast('E-posta uygulaması bulunamadı.');
                }
              } catch (_) {
                app.toast('E-posta uygulaması bulunamadı.');
              }
            },
            child: const Text('E-posta uygulamasında aç')),
        TextButton(
            onPressed: () =>
                copyToClipboard('${_subject.text}\n\n${_body.text}'),
            child: const Text('Kopyala')),
      ]),
    ]);
  }
}
