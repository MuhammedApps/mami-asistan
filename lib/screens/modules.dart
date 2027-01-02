import 'dart:math';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'chat.dart' show copyToClipboard;
import 'lists.dart';

Widget _off(AppState app, String name) => MamiPage(title: name, children: [
      emptyNote('$name kapalı. Ayarlar ekranından açabilirsiniz.'),
      Center(
          child: FilledButton(
              onPressed: () => app.go(Section.settings),
              child: const Text('Ayarlara git'))),
    ]);

/// Derin Araştırma ekranı.
class ResearchScreen extends StatefulWidget {
  const ResearchScreen({super.key});
  @override
  State<ResearchScreen> createState() => _ResearchScreenState();
}

class _ResearchScreenState extends State<ResearchScreen> {
  final _question = TextEditingController();

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.deepResearch) return _off(app, 'Derin Araştırma');
    final running = app.researchStep != null;
    return MamiPage(title: 'Derin Araştırma', children: [
      Text(
          'Soru alt sorulara ayrılır, sayfalar açılıp okunur ve kaynaklı rapor '
          'yazılır. Sorular DuckDuckGo ve Vikipedi\'de aranır, okunan metinler '
          'Gemini\'ye gönderilir (2 istek).',
          style: TextStyle(color: MamiColors.muted)),
      const SizedBox(height: 10),
      TextField(
          controller: _question,
          minLines: 1,
          maxLines: 3,
          enabled: !running,
          decoration: const InputDecoration(labelText: 'Araştırma sorusu')),
      const SizedBox(height: 8),
      running
          ? Row(children: [
              const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Expanded(child: Text(app.researchStep!)),
              TextButton(
                  onPressed: app.cancelResearch, child: const Text('Durdur')),
            ])
          : Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                  icon: const Icon(Icons.travel_explore),
                  onPressed: () => app.deepResearch(_question.text),
                  label: const Text('Araştır'))),
      if (app.researchError != null)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(app.researchError!,
                style: const TextStyle(color: Colors.orange))),
      if (app.report != null) ...[
        const SizedBox(height: 12),
        Row(children: [
          Text('${app.report!.read.length} sayfa okundu'),
          const Spacer(),
          TextButton.icon(
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Kopyala'),
              onPressed: () async {
                await copyToClipboard(app.report!.markdown);
                app.toast('Rapor kopyalandı.');
              }),
        ]),
        SelectableText(app.report!.markdown),
      ],
    ]);
  }
}

/// Brain Map: dokunulabilir bağlantı grafiği.
class BrainScreen extends StatefulWidget {
  const BrainScreen({super.key});
  @override
  State<BrainScreen> createState() => _BrainScreenState();
}

const _colors = {
  NodeKind.chat: Color(0xFF4FC3F7),
  NodeKind.note: Color(0xFFFFCA28),
  NodeKind.task: Color(0xFF66BB6A),
  NodeKind.reminder: Color(0xFFFF8A65),
  NodeKind.document: Color(0xFFBA68C8),
  NodeKind.book: Color(0xFFA1887F),
};

/// Basit kuvvet yerleşimi; 60 düğüme kadar anlıktır.
Map<String, Offset> brainLayout(BrainGraph g, double size) {
  final n = g.nodes.length;
  final pos = [
    for (var i = 0; i < n; i++)
      Offset(cos(2 * pi * i / n), sin(2 * pi * i / n)) * size * .35
  ];
  final index = {for (var i = 0; i < n; i++) g.nodes[i].id: i};
  final k = size / (sqrt(n) + 1);
  for (var step = 0; step < 120; step++) {
    final move = List.filled(n, Offset.zero);
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final d = pos[i] - pos[j];
        final len = max(d.distance, 1.0);
        final push = d / len * (k * k / len);
        move[i] += push;
        move[j] -= push;
      }
      move[i] -= pos[i] * .08;
    }
    for (final l in g.links) {
      final a = index[l.a]!, b = index[l.b]!;
      final d = pos[a] - pos[b];
      final pull = d * (d.distance / k / 3);
      move[a] -= pull;
      move[b] += pull;
    }
    final limit = k * (1 - step / 120) * .4;
    for (var i = 0; i < n; i++) {
      final len = move[i].distance;
      if (len > 0) pos[i] += move[i] / len * min(len, limit);
      final m = size / 2 - 30;
      pos[i] = Offset(pos[i].dx.clamp(-m, m), pos[i].dy.clamp(-m, m));
    }
  }
  final center = Offset(size / 2, size / 2);
  return {for (var i = 0; i < n; i++) g.nodes[i].id: pos[i] + center};
}

class _BrainPainter extends CustomPainter {
  _BrainPainter(this.graph, this.at, this.matches);
  final BrainGraph graph;
  final Map<String, Offset> at;
  final Set<String> matches;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..strokeWidth = 1;
    for (final l in graph.links) {
      line.color = l.manual ? MamiColors.cyan : MamiColors.border;
      canvas.drawLine(at[l.a]!, at[l.b]!, line);
    }
    for (final node in graph.nodes) {
      final p = at[node.id]!;
      final on = matches.contains(node.id);
      final color = _colors[node.kind]!;
      canvas.drawCircle(
          p, on ? 9 : 6, Paint()..color = color.withValues(alpha: on ? 1 : .3));
      final label = TextPainter(
          text: TextSpan(
              text: node.title.length > 18
                  ? '${node.title.substring(0, 18)}…'
                  : node.title,
              style: TextStyle(
                  fontSize: 10,
                  color: on ? MamiColors.muted : MamiColors.border)),
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: 110);
      label.paint(canvas, p + Offset(-label.width / 2, 10));
    }
  }

  @override
  bool shouldRepaint(_BrainPainter old) => true;
}

class _BrainScreenState extends State<BrainScreen> {
  String _query = '';
  String _layoutKey = '';
  Map<String, Offset> _layout = const {};
  static const _size = 640.0;

  Future<void> _edit(AppState app, BrainEdit edit) async {
    app.stores.brain.items.add(edit);
    await app.stores.brain.save();
    if (mounted) setState(() {});
  }

  void _open(AppState app, BrainNode node) {
    final id = node.id.substring(node.id.indexOf(':') + 1);
    if (node.kind == NodeKind.chat) {
      final chat = app.stores.chats.items.where((c) => c.id == id).firstOrNull;
      if (chat != null) app.controller.openConversation(chat);
    }
    app.go(switch (node.kind) {
      NodeKind.chat => Section.chat,
      NodeKind.task => Section.tasks,
      NodeKind.reminder => Section.reminders,
      NodeKind.book => Section.pdf,
      NodeKind.note => Section.profile,
      NodeKind.document => Section.files,
    });
  }

  Future<void> _details(AppState app, BrainGraph g, BrainNode node) {
    final byId = {for (final n in g.nodes) n.id: n};
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .7),
          child: ListView(shrinkWrap: true, children: [
            ListTile(title: Text(node.title), subtitle: Text(node.kind.label)),
            for (final l in g.links)
              if (l.a == node.id || l.b == node.id)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.link),
                  title: Text(byId[l.a == node.id ? l.b : l.a]!.title),
                  subtitle: Text(l.reason),
                  trailing: IconButton(
                      tooltip: 'Bağı kaldır',
                      icon: const Icon(Icons.link_off),
                      onPressed: () {
                        Navigator.pop(sheet);
                        app.stores.brain.items.removeWhere((e) =>
                            e.type == 'link' && e.between(l.a, l.b));
                        _edit(app, BrainEdit('cut', l.a, l.b));
                      }),
                ),
            OverflowBar(alignment: MainAxisAlignment.center, children: [
              TextButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Kaynağı aç'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _open(app, node);
                  }),
              TextButton.icon(
                  icon: const Icon(Icons.add_link),
                  label: const Text('Bağla'),
                  onPressed: () async {
                    Navigator.pop(sheet);
                    final other = await showDialog<String>(
                        context: context,
                        builder: (d) => SimpleDialog(
                                title: const Text('Neyle bağlansın?'),
                                children: [
                                  for (final n in g.nodes)
                                    if (n.id != node.id)
                                      SimpleDialogOption(
                                          onPressed: () =>
                                              Navigator.pop(d, n.id),
                                          child: Text(
                                              '${n.kind.label}: ${n.title}'))
                                ]));
                    if (other == null) return;
                    app.stores.brain.items.removeWhere((e) =>
                        e.type == 'cut' && e.between(node.id, other));
                    await _edit(app, BrainEdit('link', node.id, other));
                  }),
              TextButton.icon(
                  icon: const Icon(Icons.visibility_off_outlined),
                  label: const Text('Haritadan gizle'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _edit(app, BrainEdit('hide', node.id));
                  }),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.brainMap) return _off(app, 'Brain Map');
    final g = buildBrain(app.stores, app.stores.brain.items,
        vectors: app.brainVectors);
    final found = g.search(_query);
    final matches = {for (final n in found) n.id};
    // Yerleşim yalnız veri değişince hesaplanır (eski bilgisayarlar için).
    final key = '${[for (final n in g.nodes) n.id]}'
        '${[for (final l in g.links) '${l.a}>${l.b}']}';
    if (key != _layoutKey) {
      _layoutKey = key;
      _layout = brainLayout(g, _size);
    }
    final at = _layout;
    return MamiPage(title: 'Brain Map', children: [
      Text(
          'Bağlar ortak kelimelerden çıkarılır; anlam analizi değildir. '
          'Bir noktaya dokunun. "Anlamca bağla" seçilmedikçe hiçbir şey '
          'gönderilmez.',
          style: TextStyle(color: MamiColors.muted)),
      const SizedBox(height: 8),
      TextField(
          decoration: const InputDecoration(
              labelText: 'Ara', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => _query = v)),
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: Text(app.brainBusy ? 'Bağlanıyor…' : 'Anlamca bağla'),
              onPressed: app.brainBusy ? null : app.linkByMeaning)),
      if (g.nodes.isEmpty)
        emptyNote('Not, görev veya sohbet ekledikçe harita oluşur.')
      else
        SizedBox(
          height: 420,
          child: ClipRect(
            child: InteractiveViewer(
              minScale: .4,
              maxScale: 3,
              child: FittedBox(
                child: GestureDetector(
                  onTapUp: (d) {
                    for (final n in g.nodes) {
                      if ((at[n.id]! - d.localPosition).distance < 24) {
                        _details(app, g, n);
                        return;
                      }
                    }
                  },
                  child: Semantics(
                    label: 'Bağlantı haritası: ${g.nodes.length} kayıt, '
                        '${g.links.length} bağ. Liste aşağıdadır.',
                    child: CustomPaint(
                        size: const Size.square(_size),
                        painter: _BrainPainter(g, at, matches)),
                  ),
                ),
              ),
            ),
          ),
        ),
      Wrap(spacing: 10, children: [
        for (final e in _colors.entries)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 10, color: e.value),
            const SizedBox(width: 4),
            Text(e.key.label, style: const TextStyle(fontSize: 12)),
          ]),
      ]),
      for (final n in found.take(_query.isEmpty ? 10 : 30))
        ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 12, color: _colors[n.kind]),
            title: Text(n.title),
            subtitle: Text(n.kind.label),
            onTap: () => _details(app, g, n)),
      if (app.stores.brain.items.isNotEmpty)
        TextButton(
            onPressed: () async {
              if (!await confirmDialog(context, 'Düzeltmeler silinsin mi?',
                  'Gizlenen noktalar ve elle yapılan bağlar sıfırlanır.')) {
                return;
              }
              app.stores.brain.items.clear();
              await app.stores.brain.save();
              if (mounted) setState(() {});
            },
            child: const Text('Düzeltmeleri sıfırla')),
    ]);
  }
}

/// Gizlilik Kalkanı ve işlem geçmişi.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final log = app.stores.audit.items;
    return MamiPage(title: 'Güvenlik', children: [
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Gizlilik Kalkanı'),
          subtitle: const Text(
              'E-posta, telefon, adres, IBAN, kart, TC no, anahtar veya dosya '
              'gönderilmeden önce sorar. Eski iletilerde bunları gizler.'),
          value: app.settings.privacyShield,
          onChanged: (v) async {
            app.settings.privacyShield = v;
            await app.settings.save();
            setState(() {});
          }),
      const Text('Hangi veri nereye gider?',
          style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(
          '• Sohbet, dosya, görüntü: Google Gemini (Groq/Grok seçtiyseniz '
          'yazılı sohbet oraya).\n'
          '• Gemini ile yazıya dökme açıksa sesiniz: Google Gemini.\n'
          '• Araştırma sorguları: DuckDuckGo, Vikipedi, Google Haberler.\n'
          '• Hava durumu: şehir adı hava servisine.\n'
          '• Notlar, görevler, geçmiş: yalnızca cihazlarınızda.\n'
          'Kalkan ses kaydının ve araçla okunan notların içini tarayamaz.',
          style: TextStyle(color: MamiColors.muted)),
      const SizedBox(height: 14),
      Row(children: [
        const Text('İşlem geçmişi',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const Spacer(),
        if (log.isNotEmpty)
          TextButton(
              onPressed: () async {
                log.clear();
                await app.stores.audit.save();
                setState(() {});
              },
              child: const Text('Temizle')),
      ]),
      if (log.isEmpty) emptyNote('Henüz kayıt yok.'),
      for (final e in log.take(100))
        ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(e.what),
            subtitle: Text(trWhen(e.time, DateTime.now()))),
    ]);
  }
}

/// Gönderim onayı penceresi.
Future<Consent> consentDialog(BuildContext context, Outgoing o) async {
  final kinds = {for (final f in o.findings) f.kind.label};
  return await showDialog<Consent>(
        context: context,
        barrierDismissible: false,
        builder: (d) => AlertDialog(
          title: Text('${o.provider} servisine gönderilsin mi?'),
          content: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (kinds.isNotEmpty)
                    Text('Hassas bilgi: ${kinds.join(', ')}',
                        style: const TextStyle(color: Colors.orange)),
                  const SizedBox(height: 8),
                  Text(o.text),
                  if (o.attachment != null) ...[
                    const SizedBox(height: 8),
                    Text('Dosya: ${o.attachment}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(o.preview.isEmpty
                        ? 'Dosyanın tamamı gönderilir; içeriği burada '
                            'gösterilemiyor.'
                        : '${o.preview}\n… (dosyanın tamamı gönderilir)'),
                  ],
                ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, Consent.cancel),
                child: const Text('Gönderme')),
            if (kinds.isNotEmpty)
              FilledButton(
                  onPressed: () => Navigator.pop(d, Consent.sendMasked),
                  child: const Text('Gizleyip gönder')),
            TextButton(
                onPressed: () => Navigator.pop(d, Consent.send),
                child: const Text('Olduğu gibi gönder')),
          ],
        ),
      ) ??
      Consent.cancel;
}
