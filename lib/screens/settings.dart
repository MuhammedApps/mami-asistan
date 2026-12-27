import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../services/settings.dart';
import '../services/voice.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/key_link.dart';
import 'lists.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _key = TextEditingController();
  final _name = TextEditingController();
  bool _hasKey = false;
  bool _init = false;
  String? _status;
  List<String> _models = geminiSuggestedModels;
  List<String> _voices = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final app = AppScope.of(context);
    _name.text = app.settings.userName;
    final speaker = app.controller.speaker;
    if (speaker is AndroidSpeaker) {
      speaker.turkishVoices().then((v) {
        if (mounted) setState(() => _voices = v);
      }, onError: (Object _) {});
    }
    app.keys.read().then((k) {
      if (mounted) setState(() => _hasKey = k.isNotEmpty);
    });
  }

  @override
  void dispose() {
    _key.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveKey(AppState app) async {
    if (_key.text.trim().isEmpty) return;
    await app.keys.write(_key.text);
    await app.refreshKey();
    _key.clear();
    setState(() {
      _hasKey = true;
      _status = app.keys.persistent
          ? 'Anahtar güvenli kasaya kaydedildi.'
          : 'Güvenli kasa bulunamadı: anahtar yalnızca bu oturumda tutulacak. '
              '(Linux: gnome-keyring veya KWallet kurun.)';
    });
    app.controller.warning = null;
  }

  Future<void> _test(AppState app) async {
    setState(() => _status = 'Deneniyor…');
    String result;
    try {
      final models =
          await app.controller.gemini.listModels(await app.keys.read());
      _models = {
        ...geminiSuggestedModels.where(models.contains),
        ...models.where((m) => m.startsWith('gemini')),
      }.toList();
      result = 'Bağlantı başarılı.';
    } catch (e) {
      result = '$e';
    }
    if (mounted) setState(() => _status = result);
  }

  void _change(AppState app, void Function(Settings) edit) {
    edit(app.settings);
    app.settings.save();
    app.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings;
    final facts = app.stores.memory.items.where((m) => !m.isNote).toList();
    final models = {..._models, s.model}.toList();

    Widget block(String title, List<Widget> children) => gap(Panel(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [SectionTitle(title), ...children])));

    return MamiPage(title: 'Ayarlar', children: [
      block('AI SERVİSİ — GEMINI (ÜCRETSİZ KATMAN)', [
        Text(_hasKey ? 'Kayıtlı anahtar var.' : 'Anahtar girilmemiş.'),
        const SizedBox(height: 8),
        const ApiKeyLink(),
        const SizedBox(height: 6),
        const Text(
            'Google hesabınızla giriş yapın, "Create API key" düğmesine basın, '
            'anahtarı kopyalayıp aşağıya yapıştırın.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        const SelectableText(apiKeyUrl,
            style: TextStyle(color: MamiColors.cyan, fontSize: 12)),
        const SizedBox(height: 8),
        TextField(
          controller: _key,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _saveKey(app),
          decoration: const InputDecoration(labelText: 'API anahtarı'),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
              onPressed: () => _saveKey(app), child: const Text('Kaydet')),
          OutlinedButton(
              onPressed: _hasKey ? () => _test(app) : null,
              child: const Text('Bağlantıyı dene')),
          TextButton(
              onPressed: _hasKey
                  ? () async {
                      await app.keys.write('');
                      await app.refreshKey();
                      setState(() {
                        _hasKey = false;
                        _status = 'Anahtar silindi.';
                      });
                    }
                  : null,
              child: const Text('Anahtarı sil')),
        ]),
        if (_status != null) Text(_status!),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: ValueKey(s.model),
          initialValue: s.model,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Model'),
          items: [
            for (final m in models) DropdownMenuItem(value: m, child: Text(m))
          ],
          onChanged: (m) => _change(app, (s) => s.model = m!),
        ),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hızlı yanıt'),
            subtitle: const Text('Model daha kısa düşünür'),
            value: s.fastReplies,
            onChanged: (v) => _change(app, (s) => s.fastReplies = v)),
        const Text(
            'Ücretsiz katman için faturalandırması KAPALI bir projede anahtar '
            'oluşturun. MAMI ücretli plana geçiş yapmaz. Google, ücretsiz '
            'katmandaki içerikleri ürünlerini geliştirmek için kullanabilir: '
            'hassas bilgi göndermeyin.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
      ]),
      block('SESLİ AYARLAR', [
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Yanıtları sesli oku'),
            value: s.speakReplies,
            onChanged: (v) => _change(app, (s) => s.speakReplies = v)),
        Text('Konuşma hızı: ${s.speechRate.toStringAsFixed(1)}x'),
        Slider(
            value: s.speechRate,
            min: 0.6,
            max: 1.6,
            divisions: 10,
            onChanged: (v) => _change(app, (s) => s.speechRate = v)),
        Text('Ses kalınlığı (düşük = erkek tonu): '
            '${s.speechPitch.toStringAsFixed(2)}'),
        Slider(
            value: s.speechPitch,
            min: 0.5,
            max: 1.3,
            divisions: 16,
            onChanged: (v) => _change(app, (s) => s.speechPitch = v)),
        if (_voices.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            key: ValueKey(s.voiceName),
            initialValue:
                _voices.contains(s.voiceName) ? s.voiceName : '',
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'Telefondaki Türkçe sesler (deneyip seçin)'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Sistem sesi')),
              for (final v in _voices)
                DropdownMenuItem(value: v, child: Text(v))
            ],
            onChanged: (v) => _change(app, (s) => s.voiceName = v!),
          ),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
              onPressed: () async {
                try {
                  await app.controller.speaker.speak('Merhaba, ben MAMI.');
                } catch (e) {
                  app.toast('Sesli yanıt kullanılamıyor: $e');
                }
              },
              child: const Text('Sesi dene')),
        ),
      ]),
      block('GÖRÜNÜM', [
        TextField(
            controller: _name,
            onChanged: (v) => _change(app, (s) => s.userName = v.trim()),
            decoration: const InputDecoration(labelText: 'Adınız')),
        const SizedBox(height: 10),
        const Text('Animasyonlar (eski bilgisayarda "Az" veya "Kapalı")'),
        const SizedBox(height: 6),
        SegmentedButton<AnimationLevel>(
          segments: const [
            ButtonSegment(value: AnimationLevel.full, label: Text('Açık')),
            ButtonSegment(value: AnimationLevel.low, label: Text('Az')),
            ButtonSegment(value: AnimationLevel.off, label: Text('Kapalı')),
          ],
          selected: {s.animation},
          onSelectionChanged: (v) => _change(app, (s) => s.animation = v.first),
        ),
      ]),
      block('HAFIZA', [
        if (facts.isEmpty)
          const Text('Kayıtlı bilgi yok. "Bunu hatırla: …" diyebilirsiniz.',
              style: TextStyle(color: MamiColors.muted)),
        for (final m in facts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(m.text),
            trailing: IconButton(
                tooltip: 'Unut',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => app.controller.forget(m)),
          ),
      ]),
      block('GİZLİLİK', [
        const Text(
            'Sohbetler, görevler, notlar ve dosyalar bu cihazda (şifrelenmeden) '
            'saklanır. Gemini\'ye mesajlarınız, hafızanız, notlarınız ve '
            'eklediğiniz dosyalar gönderilir.'),
        const SizedBox(height: 8),
        OutlinedButton(
            onPressed: () async {
              if (!await confirmDialog(context, 'Tüm sohbetler silinsin mi?',
                  'Bu işlem geri alınamaz.',
                  ok: 'Sil')) {
                return;
              }
              app.controller.newConversation();
              app.stores.chats.items.clear();
              await app.stores.chats.save();
              app.refresh();
            },
            child: const Text('Sohbet geçmişini sil')),
      ]),
    ]);
  }
}
