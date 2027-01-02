import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';

/// Ctrl+K: bölümler, görevler, notlar, sohbetler ve projelerde arama.
Future<void> showMamiSearch(BuildContext context, AppState app) {
  var query = '';
  return showDialog<void>(
    context: context,
    builder: (dialog) => StatefulBuilder(builder: (context, setState) {
      final q = trLower(query.trim());
      final hits = <(IconData, String, String, VoidCallback)>[
        for (final s in Section.values)
          (s.icon, s.label, 'Bölüm', () => app.go(s)),
        for (final t in app.stores.tasks.items)
          (Icons.check_box_outlined, t.title, 'Görev',
              () => app.go(Section.tasks)),
        for (final m in app.stores.memory.items)
          (Icons.note_outlined, m.text, 'Not', () => app.go(Section.profile)),
        for (final p in app.stores.projects.items)
          (Icons.workspaces_outline, p.name, 'Proje',
              () => app.go(Section.projects)),
        for (final c in app.stores.chats.items)
          (Icons.chat_bubble_outline, c.title, 'Sohbet', () {
            app.controller.openConversation(c);
            app.go(Section.chat);
          }),
      ].where((h) => q.isEmpty || trLower(h.$2).contains(q)).take(30).toList();
      return Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 520),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Ara', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => query = v)),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final h in hits)
                  ListTile(
                      dense: true,
                      leading: Icon(h.$1),
                      title: Text(h.$2,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(h.$3),
                      onTap: () {
                        Navigator.pop(dialog);
                        h.$4();
                      }),
              ]),
            ),
          ]),
        ),
      );
    }),
  );
}
