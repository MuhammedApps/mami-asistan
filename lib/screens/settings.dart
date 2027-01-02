import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../services/autostart.dart';
import '../services/backup_files.dart';
import '../services/permissions.dart';
import '../services/settings.dart';
import '../services/own_voice.dart';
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
  bool _init = false;
  String? _status;
  List<String> _models = geminiSuggestedModels;
  List<String> _voices = const [];
  List<Monitor> _monitors = const [];
  Map<String, bool> _permissions = const {};
  String? _folder;
  AppLifecycleListener? _lifecycle;

  Future<void> _loadPermissions(Future<Map<String, bool>> from) async {
    final result = await from;
    if (!mounted) return;
    setState(() => _permissions = result);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    if (Platform.isAndroid) {
      // Telefon ayarlarından dönünce izin durumu yenilenir.
      _lifecycle = AppLifecycleListener(
          onResume: () => _loadPermissions(permissionStatus()));
    }
    final app = AppScope.of(context);
    var speaker = app.controller.speaker;
    if (speaker is EchoGuard) speaker = speaker.inner;
    if (speaker is OwnSpeaker) speaker = speaker.system;
    if (speaker is AndroidSpeaker) {
      speaker.turkishVoices().then((v) {
        if (mounted) setState(() => _voices = v);
      }, onError: (Object _) {});
    }
    app.refreshKeyIfChanged();
    app.captures.monitors().then((m) {
      if (mounted) setState(() => _monitors = m);
    });
    if (Platform.isAndroid) {
      _loadPermissions(permissionStatus());
      folderName().then((name) {
        if (mounted) setState(() => _folder = name);
      });
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _saveKey(AppState app) async {
    if (_key.text.trim().isEmpty) return;
    await app.keys.write(_key.text);
    await app.refreshKey();
    _key.clear();
    setState(() {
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
    final hasKey = app.hasKey ?? false;
    final models = {..._models, s.model}.toList();

    Widget block(String title, List<Widget> children) => gap(Panel(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [SectionTitle(title), ...children])));

    return MamiPage(title: 'Ayarlar', children: [
      block('AI SERVİSİ — GEMINI (ÜCRETSİZ KATMAN)', [
        Text(hasKey
            ? 'Kayıtlı anahtar var. Eşleşen cihazla ortak kullanılır.'
            : 'Anahtar girilmemiş. Eşleşen cihazda girilirse buraya da gelir.'),
        const SizedBox(height: 8),
        const ApiKeyLink(),
        const SizedBox(height: 6),
        Text(
            'Google hesabınızla giriş yapın, "Create API key" düğmesine basın, '
            'anahtarı kopyalayıp aşağıya yapıştırın.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        SelectableText(apiKeyUrl,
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
              onPressed: hasKey ? () => _test(app) : null,
              child: const Text('Bağlantıyı dene')),
          TextButton(
              onPressed: hasKey
                  ? () async {
                      await app.keys.write('');
                      await app.refreshKey();
                      setState(() => _status =
                          'Anahtar silindi (eşleşen cihazdan da silinir).');
                    }
                  : null,
              child: const Text('Anahtarı sil')),
        ]),
        if (_status != null) Text(_status!),
        const SizedBox(height: 10),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Güçlü yanıt'),
            subtitle: const Text(
                'Gemini 3.8 Flash. Daha iyi yanıtlar, biraz daha yavaş; ücretsiz '
                'kota dolunca hafif modele geçer.'),
            value: s.strongAnswers,
            onChanged: (v) => _change(app, (s) => s.strongAnswers = v)),
        if (!s.strongAnswers) DropdownButtonFormField<String>(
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
            title: const Text('İnternet araştırması'),
            subtitle: const Text(
                'Güncel ve bilgi sorularında sorunuz Vikipedi, DuckDuckGo ve '
                'Google Haberler\'de aranır.'),
            value: s.webSearch,
            onChanged: (v) => _change(app, (s) => s.webSearch = v)),
        for (final m in [
          ('Gizlilik Kalkanı', s.privacyShield,
              (Settings s, bool v) => s.privacyShield = v),
          ('Brain Map', s.brainMap, (Settings s, bool v) => s.brainMap = v),
          ('Derin Araştırma', s.deepResearch,
              (Settings s, bool v) => s.deepResearch = v),
          ('Otomasyon', s.automations,
              (Settings s, bool v) => s.automations = v),
          ('Yetenekler', s.skills, (Settings s, bool v) => s.skills = v),
          ('Görev Merkezi', s.mission, (Settings s, bool v) => s.mission = v),
          ('Ekran Koçu', s.coach, (Settings s, bool v) => s.coach = v),
          ('Kod Atölyesi', s.codeShop, (Settings s, bool v) => s.codeShop = v),
          ('İçerik Stüdyosu', s.creator,
              (Settings s, bool v) => s.creator = v),
          ('Kameralar', s.webcams, (Settings s, bool v) => s.webcams = v),
        ])
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Modül: ${m.$1}'),
              value: m.$2,
              onChanged: (v) => _change(app, (s) => m.$3(s, v))),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hızlı yanıt'),
            subtitle: const Text('Model daha kısa düşünür'),
            value: s.fastReplies,
            onChanged: (v) => _change(app, (s) => s.fastReplies = v)),
        Text(
            'Ücretsiz katman için faturalandırması KAPALI bir projede anahtar '
            'oluşturun. MAMI ücretli plana geçiş yapmaz. Google, ücretsiz '
            'katmandaki içerikleri ürünlerini geliştirmek için kullanabilir: '
            'hassas bilgi göndermeyin.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
      ]),
      block('SESLİ AYARLAR', [
        if (app.deepModel != null) ...[
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Güçlü çevrim dışı dinleme (Whisper)'),
              subtitle: Text(app.deepModel!.installed
                  ? 'Mikrofon düğmesi ve komutlar cihazda, internetsiz tanınır.'
                  : 'Önce modeli indirin (yaklaşık 380 MB, bir kez; Wi-Fi '
                      'önerilir).'),
              value: s.deepListening && app.deepModel!.installed,
              onChanged: app.deepModel!.installed
                  ? (v) => _change(app, (s) => s.deepListening = v)
                  : null),
          if (app.modelProgress != null) ...[
            LinearProgressIndicator(value: app.modelProgress),
            Text('İndiriliyor: %${(app.modelProgress! * 100).floor()}'),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: app.deepModel!.installed
                  ? TextButton.icon(
                      onPressed: app.deleteModel,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Modeli sil'))
                  : FilledButton.icon(
                      onPressed: app.downloadModel,
                      icon: const Icon(Icons.download),
                      label: const Text('Modeli indir')),
            ),
        ],
        if (Platform.isAndroid)
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('Konumdan şehrimi bul'),
              subtitle: Text(s.locationCity.isEmpty
                  ? 'Yaklaşık konum izni ister; hava durumu için kullanılır.'
                  : 'Son bulunan: ${s.locationCity}'),
              onTap: () async {
                await app.findCity();
                if (mounted) setState(() {});
              }),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Güçlü dinleme (internet)'),
            subtitle: const Text(
                'Komutları telefonda Google, bilgisayarda Gemini tanır. İnternet '
                'yoksa kendi motoru devreye girer. "Hey MAMI" her zaman '
                'cihazda dinlenir.'),
            value: s.strongListening,
            onChanged: (v) => _change(app, (s) => s.strongListening = v)),
        if (Platform.isLinux)
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bilgisayar açılınca MAMI başlasın'),
              value: autostartEnabled(),
              onChanged: (v) => _change(app, (_) => setAutostart(v))),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('MAMI\'nin kendi dinleme motoru'),
            subtitle: const Text(
                'Çevrimdışı. Kapatırsanız telefonda Google, bilgisayarda Gemini '
                'tanır (daha doğru, internet gerekir).'),
            value: s.ownEngine,
            onChanged: (v) => _change(app, (s) => s.ownEngine = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('MAMI\'nin kendi sesi (erkek)'),
            subtitle: const Text('Kapalıyken cihazın sistem sesi kullanılır'),
            value: s.ownVoice,
            onChanged: (v) => _change(app, (s) => s.ownVoice = v)),
        DropdownButtonFormField<String>(
          initialValue: s.voiceChoice,
          decoration: const InputDecoration(labelText: 'MAMI sesi'),
          items: const [
            DropdownMenuItem(
                value: '', child: Text('Otomatik (pembede kadın)')),
            DropdownMenuItem(value: 'erkek', child: Text('Erkek')),
            DropdownMenuItem(value: 'kadin', child: Text('Kadın')),
            DropdownMenuItem(value: 'cihaz', child: Text('Cihazın sesi')),
          ],
          onChanged: (v) => _change(app, (s) => s.voiceChoice = v!),
        ),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sürekli sohbet'),
            subtitle: const Text(
                'Sesli yanıttan sonra tekrar dinler. Susunca veya "bu kadar" '
                'deyince biter. Konuşurken "dur" diyebilirsiniz.'),
            value: s.continuous,
            onChanged: (v) => _change(app, (s) => s.continuous = v)),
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
        Text('Sistem sesi kalınlığı (düşük = erkek tonu): '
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
      block('GÖREVLER', [
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Verdiğim görevleri onaysız yap'),
            subtitle: const Text(
                'Telefonda ve bilgisayarda ayrı ayrı ayarlanır. İnternet '
                'sonucu veya dosya okunan sohbette modelin kendi önerdiği '
                'işlem yine sorulur.'),
            value: s.autoRun,
            onChanged: (v) => _change(app, (s) => s.autoRun = v)),
      ]),
      block('İZİNLER', [
        if (Platform.isAndroid) ...[
          for (final p in permissionLabels.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_permissions[p.key] == true
                  ? Icons.check_circle
                  : Icons.cancel_outlined),
              title: Text(p.value),
              subtitle: Text(
                  _permissions[p.key] == true ? 'İzin verildi' : 'İzin yok'),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
                onPressed: () async {
                  await _loadPermissions(requestPermissions());
                  await app.applyWake();
                },
                child: const Text('İzinleri iste')),
            const OutlinedButton(
                onPressed: openAppSettings,
                child: Text('Telefon ayarlarında aç')),
          ]),
          const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.layers),
              title: Text('Diğer uygulamaların üzerinde göster'),
              subtitle: Text(
                  'İsteğe bağlı: MAMI arkadayken sesle arama, harita gibi '
                  'ekranları açabilmek için.'),
              trailing: Icon(Icons.open_in_new),
              onTap: openOverlaySettings),
          const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.notifications_active_outlined),
              title: Text('Bildirim erişimi'),
              subtitle: Text(
                  'İsteğe bağlı: "bildirimlerimi oku" için. İçerik Gemini\'ye '
                  'gönderilmez.'),
              trailing: Icon(Icons.open_in_new),
              onTap: openNotificationAccess),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_open),
              title: const Text('Dosya klasörü'),
              subtitle: Text(_folder == null
                  ? 'Sesle açılacak dosyalar için bir klasör seçin (ör. Belgeler)'
                  : 'Seçili: $_folder'),
              onTap: () async {
                final name = await folderName(pick: true);
                if (mounted) setState(() => _folder = name);
              }),
          Text(
              'İzinlerin kalıcı olması için telefon ayarlarında "Kullanılmıyorsa '
              'izinleri kaldır" seçeneğini kapatın.',
              style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        ] else ...[
          for (final p in <(String, bool, void Function(Settings, bool))>[
            ('Mikrofon', s.allowMic, (s, v) => s.allowMic = v),
            ('Kamera', s.allowCamera, (s, v) => s.allowCamera = v),
            ('Ekran görüntüsü', s.allowScreen, (s, v) => s.allowScreen = v),
            (
              'Telefondan komut alma',
              s.allowRemote,
              (s, v) => s.allowRemote = v
            ),
          ])
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.$1),
                value: p.$2,
                onChanged: (v) {
                  _change(app, (s) => p.$3(s, v));
                  app.applyWake();
                }),
        ],
      ]),
      if (Platform.isAndroid)
        block('YAN TUŞ VE BİLDİRİM', [
          OutlinedButton(
              onPressed: app.openAssistantSettings,
              child: const Text('MAMI\'yi varsayılan asistan yap')),
          Text(
              'Açılan ekranda dijital asistan olarak MAMI Asistan\'ı seçin. '
              'Bazı telefonlarda yan tuş ayarından da "asistan" seçilmelidir.',
              style: TextStyle(color: MamiColors.muted, fontSize: 12)),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bildirim gelince haber ver'),
              subtitle: const Text(
                  'Bildirim erişimi açık ve MAMI çalışıyor olmalı.'),
              value: s.announce,
              onChanged: (v) => _change(app, (s) => s.announce = v)),
        ]),
      block('DİĞER AI SERVİSİ (İSTEĞE BAĞLI)', [
        DropdownButtonFormField<String>(
            initialValue: s.provider,
            items: [
              const DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
              for (final e in altProviders.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value.label)),
            ],
            onChanged: (v) => _change(app, (s) => s.provider = v ?? 'gemini')),
        if (s.provider != 'gemini') ...[
          _SecretField(
              key: ValueKey(s.provider),
              label: 'API anahtarı',
              store: app.altKeys?[s.provider]),
          TextFormField(
              key: ValueKey('model-${s.provider}'),
              initialValue: s.altModels[s.provider] ??
                  altProviders[s.provider]!.model,
              decoration: const InputDecoration(labelText: 'Model adı'),
              onChanged: (v) =>
                  _change(app, (s) => s.altModels[s.provider] = v.trim())),
        ],
        Text(
            'Yalnız yazılı sohbet yanıtları içindir; ses tanıma ve dosyalar '
            'yine Gemini kullanır. Grok (xAI) her kullanımda ücret keser.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
      ]),
      block('MAİL (YALNIZCA OKUMA)', [
        TextFormField(
            initialValue: s.mailUser,
            decoration: const InputDecoration(labelText: 'E-posta adresi'),
            onChanged: (v) => _change(app, (s) => s.mailUser = v.trim())),
        _SecretField(label: 'Uygulama şifresi', store: app.mailPassword),
      ]),
      block('KAMERALAR', [
        Text(
            'Dünya haritasında, kamera sahibinin Windy.com\'da paylaştığı '
            'halka açık kameraları gösterir. Ücretsiz bir anahtar için '
            'api.windy.com/webcams adresinden "Webcams API" anahtarı alın.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        _SecretField(label: 'Windy API anahtarı', store: app.windyKey),
        TextFormField(
            initialValue: s.mailHost,
            decoration: const InputDecoration(labelText: 'IMAP sunucusu'),
            onChanged: (v) => _change(app, (s) => s.mailHost = v.trim())),
        Text(
            'Gmail: hesabınızda 2 adımlı doğrulama açıkken bir "uygulama '
            'şifresi" oluşturun; normal şifrenizi yazmayın. Sonra '
            '"maillerimi oku" deyin.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
      ]),
      if (Platform.isLinux)
        block('KÜÇÜK PENCERE', [
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Açılışta küçük canlı sohbet penceresi'),
              subtitle: const Text('Açıkken mikrofon hemen dinlemeye başlar.'),
              value: s.miniLive,
              onChanged: (v) => _change(app, (s) => s.miniLive = v)),
        ]),
      block('PORTRE', [
        Text(
            'İsterseniz kürenin yanında kendi resminiz gösterilir; seçtiğiniz '
            'görsel cihazda şifreli kalır.',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        Wrap(spacing: 8, children: [
          OutlinedButton(
              onPressed: app.pickPortrait, child: const Text('Görsel seç')),
          if (s.portrait.isNotEmpty)
            TextButton(
                onPressed: () => app.setPortrait(''),
                child: const Text('Kaldır')),
        ]),
      ]),
      if (app.wake != null)
        block('UYANDIRMA SÖZCÜĞÜ', [
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sözcükle uyandır (çevrimdışı dinleme)'),
              subtitle: Text(app.wake!.error ??
                  (app.wake!.running ? 'Dinliyor' : 'Kapalı')),
              value: s.wakeEnabled,
              onChanged: (v) {
                _change(app, (s) => s.wakeEnabled = v);
                app.applyWake();
              }),
          TextFormField(
              initialValue: s.wakeWord,
              decoration: const InputDecoration(
                  labelText: 'Sözcük (algılamazsa "asistan" deneyin)'),
              onChanged: (v) {
                _change(app, (s) => s.wakeWord = v.trim());
                app.wake!.detector.word = v.trim();
              }),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
                icon: const Icon(Icons.record_voice_over),
                label: const Text('Sesimle öğret'),
                onPressed: () => _teachWake(context, app)),
            if (s.wakeAliases.isNotEmpty)
              TextButton(
                  onPressed: () {
                    _change(app, (s) => s.wakeAliases = []);
                    app.applyWake();
                  },
                  child: const Text('Öğretilenleri sil')),
          ]),
          if (s.wakeAliases.isNotEmpty)
            Text('Öğretilen: ${s.wakeAliases.join(', ')}',
                style: TextStyle(color: MamiColors.muted, fontSize: 12)),
          Text(
              'Açıkken mikrofon sürekli çalışır, bildirim görünür ve pil '
              'tüketimi artar. Ses bu aşamada cihazdan çıkmaz. Uygulamayı son '
              'kullanılanlardan kaydırıp kapatırsanız dinleme durur.',
              style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        ]),
      if (Platform.isLinux)
        block('EKRAN ANALİZİ', [
          DropdownButtonFormField<String>(
            key: ValueKey('${s.screenTarget}${_monitors.length}'),
            initialValue: s.screenTarget.isEmpty ||
                    screenOptions(_monitors).containsKey(s.screenTarget)
                ? s.screenTarget
                : '',
            isExpanded: true,
            decoration:
                const InputDecoration(labelText: 'Analiz edilecek ekran'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Her seferinde sor')),
              for (final o in screenOptions(_monitors).entries)
                DropdownMenuItem(value: o.key, child: Text(o.value)),
            ],
            onChanged: (v) => _change(app, (s) => s.screenTarget = v!),
          ),
        ]),
      block('GÖRÜNÜM', [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
                value: false,
                label: Text('Koyu tema'),
                icon: Icon(Icons.dark_mode_outlined)),
            ButtonSegment(
                value: true,
                label: Text('Açık tema'),
                icon: Icon(Icons.light_mode_outlined)),
          ],
          selected: {s.lightTheme},
          onSelectionChanged: (v) => app.setLightTheme(v.first),
        ),
        const SizedBox(height: 10),
        const Text('Renk'),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in const [
            ('mavi', 'Mavi', Color(0xFF2F80FF)),
            ('kirmizi', 'Kırmızı', Color(0xFFE53945)),
            ('siyah', 'Siyah', Color(0xFF111111)),
            ('pembe', 'Pembe', Color(0xFFEC4899)),
          ])
            ChoiceChip(
                avatar: CircleAvatar(backgroundColor: c.$3),
                showCheckmark: false,
                label: Text(c.$2),
                selected: s.accent == c.$1,
                onSelected: (_) => app.setAccent(c.$1)),
        ]),
        if (s.femaleVoice && app.femaleModel != null) ...[
          const SizedBox(height: 8),
          Text(
              app.femaleModel!.installed
                  ? 'MAMI kadın sesiyle konuşuyor.'
                  : 'Çevrim dışı doğal kadın sesi için '
                      'indirin (yaklaşık 145 MB, bir kez). İndirilene kadar '
                      'cihazın sesi kullanılır.',
              style: TextStyle(color: MamiColors.muted, fontSize: 12)),
          if (app.femaleProgress != null) ...[
            LinearProgressIndicator(value: app.femaleProgress),
            Text('İndiriliyor: %${(app.femaleProgress! * 100).floor()}'),
          ] else if (!app.femaleModel!.installed)
            Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                    onPressed: app.downloadFemaleVoice,
                    icon: const Icon(Icons.download),
                    label: const Text('Kadın sesini indir'))),
        ],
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
      block('SABAH ÖZETİ', [
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Her sabah özet oku'),
            subtitle: const Text(
                'Hava, hatırlatıcılar ve görevler. Uygulama açık veya arka '
                'planda olmalı. "günlük özet" diyerek de istenir.'),
            value: s.briefing,
            onChanged: (v) => _change(app, (s) => s.briefing = v)),
        if (s.briefing)
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text('Saat: ${s.briefingTime}'),
              onTap: () async {
                final parts = s.briefingTime.split(':');
                final time = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                        hour: int.parse(parts[0]),
                        minute: int.parse(parts[1])));
                if (time != null) {
                  _change(app,
                      (s) => s.briefingTime = '${two(time.hour)}:${two(time.minute)}');
                }
              }),
      ]),
      block('YEDEK', [
        const Text(
            'Bilgileriniz, notlar, görevler, hatırlatıcılar ve sohbetler parola '
            'ile şifreli bir dosyaya kaydedilir. Parolayı unutursanız yedek '
            'açılamaz.'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
              onPressed: () => backupNow(context), child: const Text('Yedek al')),
          OutlinedButton(
              onPressed: () => restoreNow(context),
              child: const Text('Yedekten yükle')),
        ]),
      ]),
      block('GİZLİLİK', [
        if (app.stores.chats.memoryOnly || app.stores.chats.locked)
          Text(
              'Güvenli kasa açılamadı: sohbet geçmişi şu an diske kaydedilmiyor. '
              'gnome-keyring veya KWallet kurup uygulamayı yeniden açın.',
              style: TextStyle(color: MamiColors.orange)),
        const Text(
            'Sohbetler, bilgileriniz, görevler ve hatırlatıcılar bu cihazda '
            'şifreli saklanır; eklediğiniz dosyalar da. '
            'Gemini\'ye mesajlarınız, hafızanız, notlarınız ve '
            'eklediğiniz dosyalar gönderilir.'),
        const SizedBox(height: 8),
        OutlinedButton(
            onPressed: () async {
              if (!await confirmDialog(context, 'Tüm sohbetler silinsin mi?',
                  'Bu işlem geri alınamaz.',
                  ok: 'Sil')) {
                return;
              }
await app.controller.clearHistory();
              app.refresh();
            },
            child: const Text('Sohbet geçmişini sil')),
      ]),
    ]);
  }
}

/// Kullanıcı sözcüğü üç kez söyler; tanıyıcının duyduğu biçimler saklanır.
Future<void> _teachWake(BuildContext context, AppState app) async {
  final wake = app.wake!;
  final heard = <String>{};
  for (var i = 1; i <= 3; i++) {
    app.toast('$i/3: "${app.settings.wakeWord}" deyin…');
    try {
      final text = normalizeSpeech(await wake.dictate());
      // Çok kısa ya da uzun sözler yanlışlıkla uyandırır.
      if (text.length >= 4 && text.split(' ').length <= 3) heard.add(text);
    } catch (e) {
      app.toast('$e');
      return;
    }
  }
  if (heard.isEmpty) {
    app.toast('Anlaşılır bir şey duyulmadı; mikrofona yakın söyleyin.');
    return;
  }
  app.settings.wakeAliases = heard.toList();
  await app.settings.save();
  await app.applyWake();
  app.refresh();
  app.toast('Öğrenildi: ${heard.join(', ')}');
}

/// Gizli değer: kasaya yazılır, ekranda geri gösterilmez.
class _SecretField extends StatefulWidget {
  const _SecretField({super.key, required this.label, required this.store});
  final String label;
  final KeyStore? store;

  @override
  State<_SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<_SecretField> {
  final _text = TextEditingController();
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    widget.store?.read().then((v) {
      if (mounted) setState(() => _saved = v.isNotEmpty);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(String value) async {
    await widget.store?.write(value);
    _text.clear();
    if (mounted) setState(() => _saved = value.trim().isNotEmpty);
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _text,
        obscureText: true,
        onSubmitted: _save,
        decoration: InputDecoration(
          labelText: '${widget.label}${_saved ? ' (kayıtlı)' : ''}',
          suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                tooltip: 'Kaydet',
                onPressed: () => _save(_text.text),
                icon: const Icon(Icons.save)),
            if (_saved)
              IconButton(
                  tooltip: 'Sil',
                  onPressed: () => _save(''),
                  icon: const Icon(Icons.delete_outline)),
          ]),
        ),
      );
}
