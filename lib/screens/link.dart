import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr/qr.dart';

import '../app_state.dart';
import '../services/capture.dart';
import '../services/link.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import 'lists.dart';

class LinkScreen extends StatelessWidget {
  const LinkScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final link = app.link;
    if (link == null) {
      return const MamiPage(title: 'Cihaz Eşleştirme', children: []);
    }
    return MamiPage(title: 'Cihaz Eşleştirme', children: [
      Text(
          'Farklı ağlardan bağlanmak için iki cihaza da ücretsiz Tailscale '
          'kurup aynı hesapla giriş yapın, sonra QR kodu yeniden okutun. '
          'Tailscale yoksa cihazlar aynı Wi-Fi ağında olmalı. '
          'Görevler, hatırlatıcılar, notlar '
          've hafıza eşitlenir; metin ve dosya gönderilebilir. Bağlantı '
          'uçtan uca şifrelidir. API anahtarı ve sohbet geçmişi iki cihazda '
          'ortak olur. Eşleşme siz iptal edene kadar sürer.',
          style: TextStyle(color: MamiColors.muted)),
      const SizedBox(height: 12),
      if (link.error != null)
        gap(Text(link.error!,
            style: TextStyle(color: MamiColors.orange))),
      if (link.isHost) ..._host(context, app, link) else
        ..._phone(context, app, link),
    ]);
  }

  List<Widget> _host(BuildContext context, AppState app, LinkService link) => [
        if (!link.hosting)
          FilledButton.icon(
              onPressed: () => link.startHost(),
              icon: const Icon(Icons.qr_code),
              label: const Text('Eşleştirmeyi aç'))
        else ...[
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Telefondan kilit açma'),
              subtitle: const Text(
                  'Eşleşen telefon parmak iziyle bu bilgisayarın kilidini '
                  'açabilir. Telefonunuz ve QR kodu başkasının eline geçmesin.'),
              value: app.settings.allowUnlock,
              onChanged: (v) {
                app.settings.allowUnlock = v;
                app.settings.save();
                app.refresh();
              }),
          const Text('Telefonda MAMI > Cihaz Eşleştirme > QR kodu tara'),
          const SizedBox(height: 8),
          Center(child: QrView(link.code!)),
          const SizedBox(height: 8),
          Text(
              link.lastSeen == null
                  ? 'Telefon bekleniyor…'
                  : 'Telefon son olarak ${trTime(link.lastSeen!)} saatinde bağlandı.',
              textAlign: TextAlign.center),
          if (!link.secret.persistent)
            Text(
                'Güvenli kasa yok: eşleşme uygulama kapanınca unutulur. '
                'gnome-keyring veya KWallet kurun.',
                style: TextStyle(color: MamiColors.orange)),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link.code!));
                  app.toast('Kod kopyalandı. Kimseyle paylaşmayın.');
                },
                child: const Text('Kodu kopyala')),
            TextButton(
                onPressed: () => link.startHost(newKey: true),
                child: const Text('Yeni kod (eskisini iptal et)')),
            TextButton(
                onPressed: () => link.stopHost(), child: const Text('Kapat')),
            TextButton(
                onPressed: () async {
                  if (await confirmDialog(context, 'Eşleşme iptal edilsin mi?',
                      'Telefonun yeniden QR okutması gerekir.',
                      ok: 'İptal et')) {
                    await link.revoke();
                  }
                },
                child: const Text('Eşleşmeyi iptal et')),
          ]),
          ..._send(context, app, link),
          OutlinedButton.icon(
              onPressed: () => app.toast(link.requestPhoneCamera()),
              icon: const Icon(Icons.videocam),
              label: const Text('Telefon kamerasını canlı izle')),
        ],
        const SizedBox(height: 16),
        const SectionTitle('TELEFONDAN SESLİ KOMUTLARIM'),
        Text(
            'Telefonda bu cümleyi söylediğinizde bu bilgisayarda komut çalışır. '
            'Örnek: "müziği durdur" → playerctl pause',
            style: TextStyle(color: MamiColors.muted, fontSize: 12)),
        for (final c in app.stores.commands.items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c.phrase),
            subtitle: Text(c.run),
            trailing: IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  app.stores.commands.items.remove(c);
                  await app.stores.commands.save();
                  app.refresh();
                }),
          ),
        OutlinedButton.icon(
            onPressed: () async {
              final phrase = await textDialog(context, 'Söyleyeceğiniz cümle',
                  hint: 'tarayıcıyı aç');
              if (phrase == null || !context.mounted) return;
              final run = await textDialog(context, 'Çalışacak komut',
                  hint: 'firefox');
              if (run == null) return;
              app.stores.commands.items.add(
                  CustomCommand(id: newId(), phrase: phrase, run: run));
              await app.stores.commands.save();
              app.refresh();
            },
            icon: const Icon(Icons.add),
            label: const Text('Komut ekle')),
      ];

  List<Widget> _phone(BuildContext context, AppState app, LinkService link) => [
        if (!link.paired) ...[
          FilledButton.icon(
              onPressed: () async {
                final code = await Navigator.push<String>(context,
                    MaterialPageRoute(builder: (_) => const ScanScreen()));
                if (code != null) await link.pair(code);
              },
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('QR kodu tara')),
          TextButton(
              onPressed: () async {
                final code = await textDialog(context, 'Eşleştirme kodu',
                    hint: 'mami://pair?...');
                if (code != null) await link.pair(code);
              },
              child: const Text('Kodu elle gir')),
        ] else ...[
          Panel(
            child: Row(children: [
              Icon(Icons.circle,
                  size: 10,
                  color: link.connected ? MamiColors.green : MamiColors.orange),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(link.connected
                      ? 'Bilgisayara bağlı'
                      : 'Bağlantı bekleniyor')),
              TextButton(
                  onPressed: () => link.unpair(),
                  child: const Text('Eşleşmeyi kaldır')),
            ]),
          ),
          const SizedBox(height: 8),
          ..._send(context, app, link),
          FilledButton.icon(
              onPressed: app.streamCamera,
              icon: const Icon(Icons.videocam),
              label: const Text('Kameramı bilgisayara canlı aktar')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: () async {
                final url = await textDialog(
                    context, 'Bilgisayarda açılacak adres',
                    hint: 'youtube.com');
                if (url == null) return;
                app.toast(await link
                    .sendAction(DeviceAction(ActionType.openUrl, url)));
              },
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Bilgisayarda adres aç')),
          Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
                'Sesle veya sohbette: "bilgisayarda youtube.com aç"',
                style: TextStyle(color: MamiColors.muted, fontSize: 12)),
          ),
          if (link.pcCommands.isNotEmpty)
            Text('Bilgisayar komutlarınız: ${link.pcCommands.join(', ')}'),
        ],
      ];

  List<Widget> _send(BuildContext context, AppState app, LinkService link) => [
        const SizedBox(height: 8),
        OutlinedButton.icon(
            onPressed: () async {
              final text = await textDialog(context, 'Gönderilecek metin');
              if (text != null) app.toast(await link.sendText(text));
            },
            icon: const Icon(Icons.send),
            label: const Text('Metin gönder')),
        const SizedBox(height: 8),
        OutlinedButton.icon(
            onPressed: () async {
              try {
                final file = await app.captures.pickFile();
                if (file != null) app.toast(await link.sendFile(file));
              } on CaptureException catch (e) {
                app.toast(e.message);
              }
            },
            icon: const Icon(Icons.upload_file),
            label: const Text('Dosya gönder')),
        const SizedBox(height: 8),
        for (final text in link.received.take(5))
          gap(Panel(child: SelectableText(text))),
      ];
}

/// QR kodu beyaz zemin üzerine çizer.
class QrView extends StatelessWidget {
  const QrView(this.data, {super.key});
  final String data;

  @override
  Widget build(BuildContext context) => Container(
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        width: 280,
        height: 280,
        child: CustomPaint(painter: _QrPainter(data)),
      );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);
  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    final image = QrImage(QrCode(
        payload: QrPayload.fromString(data),
        errorCorrectLevel: QrErrorCorrectLevel.medium));
    final cell = size.width / image.moduleCount;
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var y = 0; y < image.moduleCount; y++) {
      for (var x = 0; x < image.moduleCount; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(
              Rect.fromLTWH(x * cell, y * cell, cell + 0.3, cell + 0.3), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('QR kodu tara (kamera açık)')),
        body: MobileScanner(
          onDetect: (capture) {
            for (final barcode in capture.barcodes) {
              final value = barcode.rawValue;
              if (!_done && value != null && value.startsWith('mami://')) {
                _done = true;
                Navigator.pop(context, value);
                return;
              }
            }
          },
          errorBuilder: (context, error) => const Center(
              child: Text('Kamera açılamadı. Kamera iznini kontrol edin.')),
        ),
      );
}
