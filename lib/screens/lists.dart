import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';

class MamiPage extends StatelessWidget {
  const MamiPage({super.key, required this.title, required this.children, this.fab});
  final String title;
  final List<Widget> children;
  final Widget? fab;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: fab,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      );
}

Widget emptyNote(String text) => Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: MamiColors.muted)),
    );

Widget gap(Widget child) =>
    Padding(padding: const EdgeInsets.only(bottom: 8), child: child);

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  String filter = 'Tümü';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tasks = app.stores.tasks.items
        .where((t) => switch (filter) {
              'Aktif' => !t.done,
              'Tamamlanan' => t.done,
              _ => true,
            })
        .toList();
    return MamiPage(
      title: 'Görevlerim',
      fab: FloatingActionButton(
        tooltip: 'Görev ekle',
        onPressed: () async {
          final title = await textDialog(context, 'Yeni görev');
          if (title != null) await app.controller.addTask(title);
        },
        child: const Icon(Icons.add),
      ),
      children: [
        Wrap(spacing: 8, children: [
          for (final f in ['Tümü', 'Aktif', 'Tamamlanan'])
            ChoiceChip(
                label: Text(f),
                selected: filter == f,
                onSelected: (_) => setState(() => filter = f)),
        ]),
        const SizedBox(height: 12),
        if (tasks.isEmpty) emptyNote('Burada görev yok.'),
        for (final t in tasks) gap(TaskCard(t)),
      ],
    );
  }
}

class TaskCard extends StatelessWidget {
  const TaskCard(this.task, {super.key});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Checkbox(
              value: task.done,
              onChanged: (v) {
                task.progress = v! ? 100 : 0;
                app.controller.saveTasks();
              }),
          Expanded(child: Text(task.title)),
          Text('%${task.progress}'),
          IconButton(
              tooltip: 'Görevi sil',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirmDialog(context, 'Görev silinsin mi?', task.title,
                    ok: 'Sil')) {
                  await app.controller.deleteTask(task);
                }
              }),
        ]),
        Slider(
          value: task.progress.toDouble(),
          max: 100,
          divisions: 10,
          label: '%${task.progress}',
          onChanged: (v) {
            task.progress = v.round();
            app.refresh();
          },
          onChangeEnd: (_) => app.controller.saveTasks(),
        ),
      ]),
    );
  }
}

class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  Future<void> _add(BuildContext context, AppState app) async {
    final text = await textDialog(context, 'Ne hatırlatayım?');
    if (text == null || !context.mounted) return;
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        firstDate: now,
        lastDate: now.add(const Duration(days: 730)),
        initialDate: now);
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
        context: context,
        initialTime:
            TimeOfDay.fromDateTime(now.add(const Duration(minutes: 5))));
    if (time == null) return;
    final at =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!at.isAfter(DateTime.now())) {
      app.toast('Geçmiş bir zaman seçilemez.');
      return;
    }
    await app.controller.addReminder(text, at);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = [...app.stores.reminders.items]
      ..sort((a, b) => a.at.compareTo(b.at));
    return MamiPage(
      title: 'Hatırlatıcılar',
      fab: FloatingActionButton(
          tooltip: 'Hatırlatıcı ekle',
          onPressed: () => _add(context, app),
          child: const Icon(Icons.add_alarm)),
      children: [
        if (all.isEmpty)
          emptyNote('Hatırlatıcı yok. Örnek: "yarın 09:00 rapor gönder hatırlat"'),
        for (final r in all)
          gap(Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(r.fired ? Icons.check : Icons.alarm,
                  color: r.fired ? MamiColors.muted : MamiColors.cyan),
              title: Text(r.text),
              subtitle: Text(trWhen(r.at, DateTime.now())),
              trailing: IconButton(
                  tooltip: 'Hatırlatıcıyı sil',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => app.controller.deleteReminder(r)),
            ),
          )),
      ],
    );
  }
}

class FilesScreen extends StatelessWidget {
  const FilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final files = app.captures.list();
    final notes = app.stores.memory.items.where((m) => m.isNote).toList();
    return MamiPage(
      title: 'Dosyalar ve Notlar',
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: app.attachFile,
              icon: const Icon(Icons.upload_file),
              label: const Text('Dosya ekle')),
          OutlinedButton.icon(
              onPressed: () async {
                final note = await textDialog(context, 'Yeni not');
                if (note != null) {
                  await app.controller.remember(note, isNote: true);
                }
              },
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Not ekle')),
        ]),
        const SizedBox(height: 16),
        const SectionTitle('DOSYALAR'),
        if (files.isEmpty) emptyNote('Henüz dosya eklenmedi.'),
        for (final f in files)
          gap(Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(f.mime.startsWith('image/')
                  ? Icons.image_outlined
                  : Icons.description_outlined),
              title: Text(f.name, overflow: TextOverflow.ellipsis),
              subtitle: const Text('Sormak için dokunun'),
              onTap: () => app.askAbout(f),
              trailing: IconButton(
                  tooltip: 'Dosyayı sil',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirmDialog(
                        context, 'Dosya silinsin mi?', f.name,
                        ok: 'Sil')) {
                      await app.captures.delete(f);
                      app.refresh();
                    }
                  }),
            ),
          )),
        const SizedBox(height: 16),
        const SectionTitle('NOTLAR'),
        if (notes.isEmpty) emptyNote('Not yok.'),
        for (final n in notes)
          gap(Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              title: SelectableText(n.text),
              trailing: IconButton(
                  tooltip: 'Notu sil',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => app.controller.forget(n)),
            ),
          )),
      ],
    );
  }
}
