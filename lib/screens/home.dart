import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../widgets/search.dart';
import '../services/system_stats.dart';
import '../services/voice.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/orb.dart';
import 'shell.dart';

/// Onaylanan tasarımdaki ana ekran. Bütün değerler gerçek veridir.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.compact});
  final bool compact;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _probe = SystemProbe();
  final _command = TextEditingController();
  SystemStats _stats = const SystemStats();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  Future<void> _refresh() async {
    final s = await _probe.read();
    if (mounted) setState(() => _stats = s);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _command.dispose();
    super.dispose();
  }

  Future<void> _send(AppState app) async {
    final text = _command.text.trim();
    if (text.isEmpty) return;
    _command.clear();
    app.go(Section.chat);
    await app.send(text);
  }

  Future<void> _ask(AppState app, String title, String prefix) async {
    final text = await textDialog(context, title);
    if (text == null || text.trim().isEmpty) return;
    app.go(Section.chat);
    await app.send('$prefix$text');
  }

  Widget _panel(String title, List<Widget> children,
          {String? action, VoidCallback? onAction}) =>
      Panel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle(title, action: action, onAction: onAction),
        ...children,
      ]));

  Widget _muted(String text) =>
      Text(text, style: TextStyle(color: MamiColors.muted, fontSize: 12));

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(icon, size: 15, color: MamiColors.cyan),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5))),
        ]),
      );

  Widget _status(AppState app) {
    Widget row(String name, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(name, style: const TextStyle(fontSize: 12.5))),
            Text(value,
                style: TextStyle(color: MamiColors.cyan, fontSize: 12.5)),
          ]),
        );
    final s = _stats;
    return _panel('SİSTEM DURUMU', [
      if (s.cpu != null) row('CPU', '%${s.cpu}'),
      if (s.ram != null) row('RAM', '%${s.ram}'),
      if (s.disk != null) row('Disk', '%${s.disk}'),
      if (s.temperature != null) row('Sıcaklık', '${s.temperature}°C'),
      if (app.battery != null) row('Pil', '%${app.battery}'),
      row('İnternet', app.online ? 'Bağlı' : 'Yok'),
    ]);
  }

  Widget _summary(AppState app) {
    final tasks = app.stores.tasks.items;
    return _panel('GÜNLÜK ÖZET', [
      _line(Icons.check_box_outlined,
          '${tasks.where((t) => t.done).length} görev tamamlandı'),
      _line(Icons.notifications_none,
          '${app.controller.upcomingReminders.length} bekleyen hatırlatıcı'),
      if (app.controller.unread.isNotEmpty)
        _line(Icons.mark_chat_unread_outlined,
            '${app.controller.unread.length} okunmamış bildirim'),
      if (app.placeWeather.isNotEmpty)
        _line(Icons.wb_sunny_outlined, app.placeWeather),
    ], action: 'Tümü', onAction: () {
      app.go(Section.chat);
      app.send('özet geç');
    });
  }

  Widget _tasks(AppState app) {
    final open = app.stores.tasks.items.where((t) => !t.done).take(4).toList();
    return _panel('AKTİF GÖREVLER', [
      if (open.isEmpty) _muted('Aktif görev yok.'),
      for (final t in open) ...[
        Row(children: [
          Expanded(
              child: Text(t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5))),
          Text('%${t.progress}', style: const TextStyle(fontSize: 12)),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: LinearProgressIndicator(
              value: t.progress / 100, color: MamiColors.blue),
        ),
      ],
    ], action: 'Tümü', onAction: () => app.go(Section.tasks));
  }

  Widget _upcoming(AppState app) {
    final list = app.controller.upcomingReminders.take(3).toList();
    return _panel('YAKLAŞAN GÖREVLER', [
      if (list.isEmpty) _muted('Yaklaşan hatırlatıcı yok.'),
      for (final r in list)
        _line(Icons.schedule, '${trWhen(r.at, DateTime.now())} – ${r.text}'),
    ], action: 'Tümü', onAction: () => app.go(Section.reminders));
  }

  Future<void> _notices(AppState app) => showDialog<void>(
      context: context,
      builder: (d) => SimpleDialog(title: const Text('Bildirimler'), children: [
            for (final n in app.controller.unread)
              ListTile(
                  title: Text('${n.app} – ${n.title}'),
                  subtitle: Text(n.text)),
            for (final r in app.controller.upcomingReminders.take(5))
              ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(r.text),
                  subtitle: Text(trWhen(r.at, DateTime.now()))),
            if (app.controller.unread.isEmpty &&
                app.controller.upcomingReminders.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Yeni bildirim yok.')),
          ]));

  Widget _projects(AppState app) {
    final list = app.stores.projects.items.take(3).toList();
    return _panel('PROJE MERKEZİ', [
      if (list.isEmpty) _muted('Henüz proje yok.'),
      for (final p in list)
        _line(Icons.workspaces_outline,
            '${p.name} · ${p.taskIds.length} görev'),
    ], action: 'Aç', onAction: () => app.go(Section.projects));
  }

  Widget _brain(AppState app) {
    final graph = buildBrain(app.stores, app.stores.brain.items, limit: 40);
    return _panel('BRAIN MAP', [
      _muted('${graph.nodes.length} kayıt · ${graph.links.length} bağlantı'),
      for (final l in graph.links.take(2))
        _line(Icons.link, l.reason),
    ], action: 'Haritayı aç', onAction: () => app.go(Section.brain));
  }

  Widget _cards(AppState app) {
    final cards = <(IconData, String, String, VoidCallback)>[
      (Icons.chat_bubble_outline, 'Sohbet Başlat', 'MAMI ile konuş', () {
        app.controller.newConversation();
        app.go(Section.chat);
      }),
      (Icons.add_task, 'Görev Oluştur', 'Yeni görev ekle',
          () => _ask(app, 'Yeni görev', 'görev ekle: ')),
      (Icons.search, 'Araştırma Yap', 'İnternette ara',
          () => _ask(app, 'Araştırılacak konu', 'araştır: ')),
      (Icons.note_add_outlined, 'Not Ekle', 'Hızlı not al',
          () => _ask(app, 'Yeni not', 'not al: ')),
      (Icons.terminal, 'Komut Çalıştır', 'Sesli komut yaz',
          () => _ask(app, 'Komut (ör. sesi 40 yap)', '')),
    ];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in cards)
        SizedBox(
          width: widget.compact ? 150 : 170,
          child: Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              dense: true,
              horizontalTitleGap: 8,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              leading: Icon(c.$1, color: MamiColors.cyan),
              title: Text(c.$2,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(c.$3,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: c.$4,
            ),
          ),
        ),
    ]);
  }

  Widget _quick(AppState app) => _panel('HIZLI ERİŞİM', [
        Wrap(alignment: WrapAlignment.spaceAround, children: [
          for (final q in quickActions(context, app))
            SizedBox(
              width: 76,
              child: InkWell(
                onTap: q.$3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(children: [
                    Icon(q.$1, color: MamiColors.cyan),
                    const SizedBox(height: 4),
                    Text(q.$2,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(fontSize: 10.5)),
                  ]),
                ),
              ),
            ),
        ]),
      ]);

  Widget _hero(AppState app) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: widget.compact ? 190 : 240,
          child: Stack(children: [
            Positioned.fill(
                child: ValueListenableBuilder<double>(
              valueListenable: audioLevel,
              builder: (_, level, _) => CustomPaint(
                  painter: WavePainter(level, MamiColors.cyan)),
            )),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: app.toggleMic,
                child: Orb(
                    state: app.controller.state, level: app.settings.animation),
              ),
            ),
          ]),
        ),
        Text(
            app.controller.state == AssistantState.idle
                ? 'MAMI hazır. Konuşmak için küreye dokunun.'
                : stateLabel(app.controller.state),
            textAlign: TextAlign.center,
            style: TextStyle(color: MamiColors.cyan, fontSize: 12.5)),
        const SizedBox(height: 10),
        TextField(
          controller: _command,
          onSubmitted: (_) => _send(app),
          decoration: InputDecoration(
            hintText: "MAMI'ye bir komut ver veya yaz…",
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                  tooltip: 'Mikrofon',
                  icon: const Icon(Icons.mic_none),
                  onPressed: app.toggleMic),
              IconButton(
                  tooltip: 'Gönder',
                  icon: Icon(Icons.send, color: MamiColors.cyan),
                  onPressed: () => _send(app)),
            ]),
          ),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final name = app.settings.userName.trim();
    final now = DateTime.now();
    final header = Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name.isEmpty ? 'Merhaba! 👋' : 'Merhaba $name! 👋',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          _muted('Bugün sana nasıl yardımcı olabilirim?'),
        ]),
      ),
      IconButton(
          tooltip: 'Ara (Ctrl+K)',
          icon: const Icon(Icons.search),
          onPressed: () => showMamiSearch(context, app)),
      IconButton(
          tooltip: 'Bildirimler',
          icon: Badge(
              isLabelVisible: app.controller.unread.isNotEmpty,
              label: Text('${app.controller.unread.length}'),
              child: const Icon(Icons.notifications_none)),
          onPressed: () => _notices(app)),
      if (!widget.compact) ...[
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${trTime(now)}  ·  ${trDate(now)}',
              style: const TextStyle(fontSize: 13)),
          if (app.placeWeather.isNotEmpty) _muted(app.placeWeather),
        ]),
        const SizedBox(width: 8),
      ],
      IconButton(
          tooltip: name.isEmpty ? 'Profil' : 'Profil: $name',
          icon: CircleAvatar(
              radius: 15,
              child: Text(name.isEmpty ? 'M' : name.characters.first)),
          onPressed: () => app.go(Section.profile)),
    ]);

    return LayoutBuilder(builder: (context, box) {
      const space = SizedBox(height: 10, width: 10);
      final Widget body;
      if (box.maxWidth >= 860) {
        body = Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 190, child: _status(app)),
            space,
            Expanded(child: _hero(app)),
            space,
            SizedBox(
                width: 240,
                child: Column(children: [_summary(app), space, _tasks(app)])),
          ]),
          space,
          _cards(app),
          space,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _upcoming(app)),
            space,
            Expanded(child: _quick(app)),
          ]),
          space,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _projects(app)),
            space,
            Expanded(child: _brain(app)),
          ]),
        ]);
      } else {
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _hero(app),
          space,
          Center(child: _cards(app)),
          space,
          _summary(app),
          space,
          _tasks(app),
          space,
          _upcoming(app),
          space,
          _status(app),
          space,
          _quick(app),
          space,
          _projects(app),
          space,
          _brain(app),
        ]);
      }
      return ListView(
          padding: const EdgeInsets.all(12), children: [header, space, body]);
    });
  }
}

/// Kürenin iki yanındaki ses dalgası; yükseklik gerçek ses düzeyine bağlıdır.
class WavePainter extends CustomPainter {
  WavePainter(this.level, this.color);
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.55);
    final mid = size.height / 2;
    final edge = size.width / 2 - size.height * 0.45;
    for (var x = 4.0, i = 0; x < edge; x += 6, i++) {
      final shape = ((i * 7) % 11) / 11;
      final h = 2 + shape * (6 + level * 50) * (x / edge);
      for (final px in [x, size.width - x]) {
        canvas.drawLine(Offset(px, mid - h), Offset(px, mid + h), paint);
      }
    }
  }

  @override
  bool shouldRepaint(WavePainter old) =>
      old.level != level || old.color != color;
}
