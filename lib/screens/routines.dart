import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'lists.dart';

/// Trigger Lab (skill: false) ve Skill Factory (skill: true).
class RoutinesScreen extends StatefulWidget {
  const RoutinesScreen({super.key, required this.skill});
  final bool skill;
  @override
  State<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends State<RoutinesScreen> {
  Future<void> _save(AppState app) async {
    await app.stores.routines.save();
    await app.scheduleRoutineNotices();
    if (mounted) setState(() {});
  }

  Future<void> _edit(AppState app, Routine? old) async {
    final r = await showDialog<Routine>(
        context: context,
        builder: (_) => _Editor(skill: widget.skill, old: old));
    if (r == null) return;
    final items = app.stores.routines.items;
    final i = items.indexWhere((x) => x.id == r.id);
    i < 0 ? items.add(r) : items[i] = r;
    await _save(app);
  }

  /// Dry run: hiçbir adım çalıştırılmaz, yalnız ne yapacağı gösterilir.
  Future<void> _approve(AppState app, Routine r) async {
    final now = DateTime.now();
    final ok = await confirmDialog(
        context,
        '"${r.name}" denemesi',
        '${[for (final (i, s) in r.steps.indexed) '${i + 1}. $s\n   → ${analyzeStep(s, now).permission}${analyzeStep(s, now).safe ? '' : ' (her çalışmada onay ister)'}'].join('\n')}'
            '\n\nTetik: ${r.trigger.label} ${r.value}\n'
            'Deneme sırasında hiçbir adım çalıştırılmadı.',
        ok: 'Onayla ve etkinleştir');
    if (!ok) return;
    r
      ..approved = r.signature
      ..enabled = true;
    await app.controller.audit('Etkinleştirildi: ${r.name}');
    await _save(app);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final skill = widget.skill;
    final title = skill ? 'Yetenekler' : 'Otomasyon';
    if (!(skill ? app.settings.skills : app.settings.automations)) {
      return MamiPage(title: title, children: [
        emptyNote('Bu modül kapalı. Ayarlar ekranından açabilirsiniz.')
      ]);
    }
    final items =
        app.stores.routines.items.where((r) => r.skill == skill).toList();
    return MamiPage(
      title: title,
      fab: FloatingActionButton(
          tooltip: skill ? 'Yetenek ekle' : 'Otomasyon ekle',
          onPressed: () => _edit(app, null),
          child: const Icon(Icons.add)),
      children: [
        Text(
            skill
                ? 'Kendi cümlenize adımlar bağlayın. Adımlar asistan '
                    'komutudur; kod çalıştırılmaz.'
                : 'Saat, açılış ya da elle tetiklenen adımlar. MAMI kapalıyken '
                    'günlük otomasyon için bildirim gelir; 2 saat içinde '
                    'açarsanız çalışır.',
            style: TextStyle(color: MamiColors.muted)),
        const SizedBox(height: 8),
        if (app.runningRoutine != null)
          ListTile(
              leading: const CircularProgressIndicator(),
              title: Text('Çalışıyor: ${app.runningRoutine}'),
              trailing: TextButton(
                  onPressed: app.controller.cancelRoutine,
                  child: const Text('Durdur'))),
        if (items.isEmpty) emptyNote('Henüz kayıt yok. + ile ekleyin.'),
        for (final r in items)
          gap(Card(
            child: ExpansionTile(
              title: Text(r.name),
              subtitle: Text(r.active
                  ? 'Etkin · ${r.trigger.label} ${r.value}'
                  : 'Kapalı${r.approved != r.signature ? ' · deneme ve onay gerekli' : ''}'),
              leading: Semantics(
                label: '${r.name} etkin',
                child: Switch(
                    value: r.active,
                    onChanged: (v) async {
                      if (v && r.approved != r.signature) {
                        await _approve(app, r);
                      } else {
                        r.enabled = v;
                        await _save(app);
                      }
                    }),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r.description.isNotEmpty) Text(r.description),
                for (final (i, s) in r.steps.indexed) Text('${i + 1}. $s'),
                Text('İzinler: ${r.permissions(DateTime.now()).join(', ')}',
                    style: TextStyle(color: MamiColors.muted, fontSize: 12)),
                OverflowBar(children: [
                  TextButton(
                      onPressed: () => _approve(app, r),
                      child: const Text('Dene')),
                  TextButton(
                      onPressed: r.active
                          ? () => app.runRoutine(r, byUser: true)
                          : null,
                      child: const Text('Çalıştır')),
                  TextButton(
                      onPressed: () => _edit(app, r),
                      child: const Text('Düzenle')),
                  TextButton(
                      onPressed: () async {
                        if (!await confirmDialog(
                            context, 'Silinsin mi?', r.name,
                            ok: 'Sil')) {
                          return;
                        }
                        app.stores.routines.items.remove(r);
                        await app.cancelRoutineNotice(r);
                        await _save(app);
                      },
                      child: const Text('Sil')),
                ]),
                for (final h in r.history.take(5))
                  Row(children: [
                    Expanded(
                        child: Text(
                            '${trWhen(h.time, DateTime.now())}: ${h.result}',
                            style: const TextStyle(fontSize: 12))),
                    if (h.created.isNotEmpty)
                      TextButton(
                          onPressed: () async {
                            await app.controller.undoRun(h);
                            setState(() {});
                          },
                          child: const Text('Geri al')),
                  ]),
              ],
            ),
          )),
      ],
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor({required this.skill, this.old});
  final bool skill;
  final Routine? old;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _name = TextEditingController(text: widget.old?.name);
  late final _about = TextEditingController(text: widget.old?.description);
  late final _value = TextEditingController(text: widget.old?.value);
  late final _steps = TextEditingController(text: widget.old?.steps.join('\n'));
  late TriggerType _trigger = widget.old?.trigger ??
      (widget.skill ? TriggerType.phrase : TriggerType.daily);
  late bool _weekdays = widget.old?.weekdaysOnly ?? false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _about, _value, _steps]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    final steps = [
      for (final l in _steps.text.split('\n'))
        if (l.trim().isNotEmpty) l.trim()
    ];
    final value = _value.text.trim();
    final time = RegExp(r'^([01]?\d|2[0-3])[:.][0-5]\d$');
    final error = _name.text.trim().isEmpty || steps.isEmpty
        ? 'Ad ve en az bir adım yazın.'
        : _trigger == TriggerType.daily && !time.hasMatch(value)
            ? 'Saati 09:30 biçiminde yazın.'
            : _trigger == TriggerType.phrase && value.isEmpty
                ? 'Tetik cümlesini yazın.'
                : null;
    if (error != null) return setState(() => _error = error);
    final old = widget.old;
    Navigator.pop(
        context,
        Routine(
            id: old?.id ?? newId(),
            name: _name.text.trim(),
            description: _about.text.trim(),
            steps: steps.take(10).toList(),
            skill: widget.skill,
            trigger: _trigger,
            value: value,
            weekdaysOnly: _weekdays,
            enabled: old?.enabled ?? false,
            approved: old?.approved ?? '',
            history: old?.history));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.skill ? 'Yetenek' : 'Otomasyon'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Ad')),
              TextField(
                  controller: _about,
                  decoration: const InputDecoration(labelText: 'Açıklama')),
              DropdownButtonFormField<TriggerType>(
                  initialValue: _trigger,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Tetik'),
                  items: [
                    for (final t in widget.skill
                        ? [TriggerType.phrase, TriggerType.manual]
                        : [
                            TriggerType.daily,
                            TriggerType.start,
                            TriggerType.manual
                          ])
                      DropdownMenuItem(value: t, child: Text(t.label))
                  ],
                  onChanged: (t) => setState(() => _trigger = t!)),
              if (_trigger == TriggerType.daily ||
                  _trigger == TriggerType.phrase)
                TextField(
                    controller: _value,
                    decoration: InputDecoration(
                        labelText: _trigger == TriggerType.daily
                            ? 'Saat (09:30)'
                            : 'Cümle')),
              if (!widget.skill)
                CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Koşul: yalnız hafta içi'),
                    value: _weekdays,
                    onChanged: (v) => setState(() => _weekdays = v!)),
              TextField(
                  controller: _steps,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(
                      labelText: 'Adımlar (her satıra bir komut)',
                      hintText: 'hava nasıl\ngörevlerim')),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.orange)),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Vazgeç')),
          FilledButton(onPressed: _done, child: const Text('Kaydet')),
        ],
      );
}
