import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../services/capture.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/search.dart';
import 'camera_panel.dart';
import 'chat.dart';
import 'home.dart';
import 'hub.dart';
import 'webcams.dart';
import 'link.dart';
import 'lists.dart';
import 'modules.dart';
import 'profile.dart';
import 'routines.dart';
import 'settings.dart';
import 'studio.dart';
import 'tools.dart';

/// Genişliğe göre masaüstü (3 sütun) veya mobil düzen.
class Shell extends StatelessWidget {
  const Shell({super.key});

  Widget _body(AppState app, bool compact) => switch (app.section) {
        Section.home => HomeScreen(compact: compact),
        Section.chat => ChatScreen(compact: compact),
        Section.profile => const ProfileScreen(),
        Section.tasks => const TasksScreen(),
        Section.reminders => const RemindersScreen(),
        Section.automation =>
          const RoutinesScreen(key: ValueKey(false), skill: false),
        Section.skills => const RoutinesScreen(key: ValueKey(true), skill: true),
        Section.mission => const MissionScreen(),
        Section.coach => const CoachScreen(),
        Section.code => const CodeScreen(),
        Section.creator => const CreatorScreen(),
        Section.projects => const ProjectsScreen(),
        Section.email => const EmailScreen(),
        Section.webcams => const WebcamsScreen(),
        Section.files => const FilesScreen(),
        Section.brain => const BrainScreen(),
        Section.research => const ResearchScreen(),
        Section.security => const SecurityScreen(),
        Section.pdf => const PdfScreen(),
        Section.link => const LinkScreen(),
        Section.settings => const SettingsScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): app.stopAll,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            showMamiSearch(context, app),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            app.controller.newConversation,
      },
      child: Focus(
        autofocus: true,
        child: Stack(children: [
          Positioned.fill(
              child: width >= 820
                  ? _desktop(context, app, width)
                  : _mobile(context, app)),
          // Bilgisayarda kamera, ekranı kapatmayan küçük bir pencerede açılır.
          if (app.cameraPanel)
            Positioned.fill(
              child: CameraPanel(app),
            ),
        ]),
      ),
    );
  }

  Widget _desktop(BuildContext context, AppState app, double width) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                  border:
                      Border(bottom: BorderSide(color: MamiColors.border))),
              child: Row(children: [
                Icon(Icons.graphic_eq, color: MamiColors.cyan),
                const SizedBox(width: 8),
                const Text('MAMI ASİSTAN',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                    tooltip: 'Yeni sohbet',
                    icon: const Icon(Icons.add_comment_outlined, size: 20),
                    onPressed: () {
                      app.controller.newConversation();
                      app.go(Section.chat);
                    }),
                IconButton(
                    tooltip: 'Sohbet geçmişi',
                    icon: const Icon(Icons.history, size: 20),
                    onPressed: () => showHistory(context)),
                IconButton(
                    tooltip: 'Hatırlatıcılar',
                    icon: const Icon(Icons.notifications_none, size: 20),
                    onPressed: () => app.go(Section.reminders)),
              ]),
            ),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(width: 190, child: Sidebar()),
                const VerticalDivider(width: 1),
                Expanded(child: _body(app, false)),
                if (width >= 1120 && app.section == Section.chat)
                  const SizedBox(width: 290, child: RightPanel()),
              ]),
            ),
          ]),
        ),
      );

  Widget _mobile(BuildContext context, AppState app) {
    // Ortadaki düğme mikrofondur.
    const tabs = [
      Section.home,
      Section.chat,
      Section.tasks,
      Section.profile
    ];
    final index = tabs.indexOf(app.section);
    return Scaffold(
      appBar: AppBar(
        title: Text(
            app.section == Section.chat || app.section == Section.home
                ? 'MAMI ASİSTAN'
                : app.section.label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
              tooltip: 'Sohbet geçmişi',
              icon: const Icon(Icons.history),
              onPressed: () => showHistory(context)),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(children: [
            for (final s in Section.values)
              ListTile(
                  leading: Icon(s.icon),
                  title: Text(s.label),
                  selected: s == app.section,
                  onTap: () {
                    Navigator.pop(context);
                    app.go(s);
                  }),
            const Divider(),
            for (final q in quickActions(context, app))
              ListTile(
                  leading: Icon(q.$1),
                  title: Text(q.$2),
                  onTap: () {
                    Navigator.pop(context);
                    q.$3();
                  }),
          ]),
        ),
      ),
      body: _body(app, true),
      bottomNavigationBar: NavigationBar(
        height: 64,
        backgroundColor: MamiColors.background,
        selectedIndex: index < 0 ? 0 : (index < 2 ? index : index + 1),
        onDestinationSelected: (i) {
          if (i == 2) {
            app.toggleMic();
          } else {
            app.go(tabs[i < 2 ? i : i - 1]);
          }
        },
        destinations: [
          for (final s in tabs.take(2))
            NavigationDestination(icon: Icon(s.icon), label: s.label),
          NavigationDestination(
              icon: CircleAvatar(
                  radius: 19,
                  backgroundColor: MamiColors.blue,
                  child: const Icon(Icons.graphic_eq, color: Colors.white)),
              label: 'Konuş'),
          for (final s in tabs.skip(2))
            NavigationDestination(
                icon: Icon(s.icon),
                label: s == Section.profile ? 'Profil' : s.label),
        ],
      ),
    );
  }
}

void showHistory(BuildContext context) {
  final app = AppScope.of(context);
  var query = '';
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: StatefulBuilder(
        builder: (_, update) => ListenableBuilder(
          listenable: app,
          builder: (_, _) => ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            onChanged: (v) => update(() => query = v),
            decoration: const InputDecoration(
                hintText: 'Geçmişte ara', prefixIcon: Icon(Icons.search)),
          ),
        ),
        ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Yeni sohbet'),
            onTap: () {
              app.controller.newConversation();
              app.go(Section.chat);
              Navigator.pop(sheet);
            }),
        for (final c in searchChats(app.stores.chats.items, query))
          ListTile(
            title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${c.messages.length} mesaj'),
            onTap: () {
              app.controller.openConversation(c);
              app.go(Section.chat);
              Navigator.pop(sheet);
            },
            trailing: IconButton(
                tooltip: 'Sohbeti sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => app.controller.deleteConversation(c)),
          ),
      ]),
        ),
      ),
    ),
  );
}

/// Referanstaki "Hızlı Erişim" işlemleri.
List<(IconData, String, VoidCallback)> quickActions(
        BuildContext context, AppState app) =>
    [
      (Icons.picture_as_pdf_outlined, 'PDF Yükle', app.openPdfPicker),
      (Icons.photo_camera_outlined, 'Kamera', app.takePhoto),
      (Icons.screenshot_monitor, 'Ekran Analizi', app.screenshot),
      (Icons.qr_code_2, 'Eşleştir', () => app.go(Section.link)),
      (
        Icons.note_add_outlined,
        'Not Ekle',
        () async {
          final note =
              await textDialog(app.navigatorKey.currentContext!, 'Yeni not');
          if (note != null) {
            await app.controller.remember(note, isNote: true);
            app.toast('Not kaydedildi.');
          }
        }
      ),
      (
        Icons.translate,
        'Çeviri',
        () async {
          final text = await textDialog(
              app.navigatorKey.currentContext!, 'Çevrilecek metin',
              hint: 'Türkçe ise İngilizceye, değilse Türkçeye çevrilir');
          if (text != null) {
            await app.send('Şu metni çevir (Türkçe ise İngilizceye, değilse '
                'Türkçeye), yalnızca çeviriyi yaz: $text');
          }
        }
      ),
    ];

class Sidebar extends StatefulWidget {
  const Sidebar({super.key});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock =
        Timer.periodic(const Duration(seconds: 10), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(10), children: [
          Icon(Icons.radio_button_checked,
              size: 46, color: MamiColors.cyan),
          const Text('MAMI',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          Text('ASİSTAN',
              textAlign: TextAlign.center,
              style: TextStyle(color: MamiColors.cyan, letterSpacing: 2)),
          const SizedBox(height: 14),
          for (final s in Section.values)
            ListTile(
              dense: true,
              horizontalTitleGap: 10,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              selected: s == app.section,
              selectedTileColor: MamiColors.selected,
              leading: Icon(s.icon, size: 20),
              title: Text(s.label),
              onTap: () => app.go(s),
            ),
        ]),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(14),
        child: SizedBox(
          width: double.infinity,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.circle,
                  size: 9,
                  color: app.online ? MamiColors.green : MamiColors.muted),
              const SizedBox(width: 6),
              Text(app.online ? 'Çevrimiçi' : 'Çevrimdışı'),
            ]),
            const SizedBox(height: 8),
            Text(trTime(now), style: const TextStyle(fontSize: 22)),
            Text(trDate(now), style: const TextStyle(fontSize: 11.5)),
            if (app.placeWeather.isNotEmpty)
              Text(app.placeWeather,
                  style: TextStyle(fontSize: 12, color: MamiColors.cyan)),
          ]),
        ),
      ),
    ]);
  }
}

class RightPanel extends StatelessWidget {
  const RightPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tasks =
        app.stores.tasks.items.where((t) => !t.done).take(3).toList();
    final reminders = app.controller.upcomingReminders.take(3).toList();
    final colors = [MamiColors.blue, MamiColors.orange, MamiColors.green];
    final muted = TextStyle(color: MamiColors.muted, fontSize: 12);

    Widget status(IconData icon, String name, String value, Color color) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Icon(icon, size: 16, color: MamiColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(name)),
            Text(value, style: TextStyle(color: color)),
          ]),
        );

    return ListView(padding: const EdgeInsets.all(10), children: [
      gap(Panel(
        child: Column(children: [
          const SectionTitle('HIZLI ERİŞİM'),
          LayoutBuilder(
            builder: (context, box) => Wrap(children: [
              for (final q in quickActions(context, app))
                InkWell(
                  onTap: q.$3,
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: (box.maxWidth / 4).floorToDouble(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(children: [
                        Icon(q.$1, color: MamiColors.cyan),
                        const SizedBox(height: 4),
                        Text(q.$2,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 10.5)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      )),
      gap(Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionTitle('AKTİF GÖREVLER',
              action: 'Tümünü Gör', onAction: () => app.go(Section.tasks)),
          if (tasks.isEmpty) Text('Aktif görev yok.', style: muted),
          for (final t in tasks) ...[
            Row(children: [
              Expanded(
                  child: Text(t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5))),
              Text('%${t.progress}', style: const TextStyle(fontSize: 12)),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: LinearProgressIndicator(
                  value: t.progress / 100, color: MamiColors.blue),
            ),
          ],
        ]),
      )),
      gap(Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionTitle('HATIRLATICILAR',
              action: 'Tümünü Gör', onAction: () => app.go(Section.reminders)),
          if (reminders.isEmpty)
            Text('Bekleyen hatırlatıcı yok.', style: muted),
          for (final (i, r) in reminders.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Icon(Icons.circle, size: 9, color: colors[i % 3]),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('${trWhen(r.at, DateTime.now())} – ${r.text}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5))),
              ]),
            ),
        ]),
      )),
      Panel(
        child: ValueListenableBuilder<bool>(
          valueListenable: cameraActive,
          builder: (_, camera, _) => Column(children: [
            const SectionTitle('SİSTEM DURUMU'),
            status(Icons.mic_none, 'Mikrofon',
                app.micActive ? 'Açık' : 'Kapalı',
                app.micActive ? MamiColors.red : MamiColors.green),
            status(Icons.videocam_outlined, 'Kamera',
                camera ? 'Açık' : 'Kapalı',
                camera ? MamiColors.red : MamiColors.green),
            status(Icons.wifi, 'İnternet', app.online ? 'Bağlı' : 'Yok',
                app.online ? MamiColors.green : MamiColors.orange),
            status(Icons.battery_full, 'Pil',
                app.battery == null ? '—' : '%${app.battery}', MamiColors.text),
          ]),
        ),
      ),
    ]);
  }
}
