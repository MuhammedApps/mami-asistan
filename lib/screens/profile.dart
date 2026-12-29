import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'lists.dart';

/// Kalıcı kişisel bilgiler: ad ve unutulmasını istemedikleriniz.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final controller = app.controller;
    final name = controller.userName;
    final facts = controller.facts.where((m) => !m.text.startsWith('Adım '));

    return MamiPage(title: 'Beni Tanı', children: [
      Text(
          'Buraya yazdıklarınız kalıcıdır: sohbetler silinse de durur, yalnızca '
          'siz silersiniz. Yanıt verirken Gemini\'ye gönderilir; şifre ve kart '
          'bilgisi yazmayın.',
          style: TextStyle(color: MamiColors.muted, fontSize: 12)),
      const SizedBox(height: 12),
      gap(Panel(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(Icons.person, color: MamiColors.cyan),
          title: const Text('Adım'),
          subtitle: Text(name.isEmpty ? 'Henüz yazılmadı' : name),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () async {
            final v = await textDialog(context, 'Adınız');
            if (v != null && v.trim().isNotEmpty) {
              await controller.setUserName(v);
              app.refresh();
            }
          },
        ),
      )),
      FilledButton.icon(
          onPressed: () async {
            final v = await textDialog(context, 'Unutulmasın',
                hint: 'Doğum günüm 5 Mayıs');
            if (v != null && v.trim().isNotEmpty) {
              await controller.remember(v.trim());
              app.refresh();
            }
          },
          icon: const Icon(Icons.add),
          label: const Text('Bilgi ekle')),
      const SizedBox(height: 10),
      for (final m in facts)
        gap(Panel(
          padding: EdgeInsets.zero,
          child: ListTile(
            title: Text(m.text),
            trailing: IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirmDialog(
                      context, 'Bilgi silinsin mi?', m.text,
                      ok: 'Sil')) {
                    await controller.forget(m);
                    app.refresh();
                  }
                }),
          ),
        )),
    ]);
  }
}
