import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:mami_core/mami_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../theme.dart';
import 'lists.dart';

/// Dünya haritasında, kamera sahibinin kendi paylaştığı halka açık
/// kameralar (Windy.com Webcams API). Sohbette "X kameralarını göster" de
/// aynı kaynağı kullanır.
class WebcamsScreen extends StatefulWidget {
  const WebcamsScreen({super.key});
  @override
  State<WebcamsScreen> createState() => _WebcamsScreenState();
}

class _WebcamsScreenState extends State<WebcamsScreen> {
  final _place = TextEditingController();
  final _map = MapController();

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _search(AppState app) async {
    final place = _place.text.trim();
    if (place.isEmpty) return;
    await app.searchWebcams(place);
    final first = app.webcamResults.firstOrNull;
    if (first != null) {
      _map.move(LatLng(first.lat, first.lon), 11);
    }
  }

  void _open(AppState app, Webcam cam) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (cam.thumbnail.isNotEmpty)
              ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(cam.thumbnail,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink())),
            const SizedBox(height: 10),
            Text(cam.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (cam.place.isNotEmpty) Text(cam.place),
            const SizedBox(height: 10),
            FilledButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text("Windy.com'da canlı izle"),
                onPressed: () {
                  Navigator.pop(sheet);
                  launchUrl(Uri.parse(cam.pageUrl),
                      mode: LaunchMode.externalApplication);
                }),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.settings.webcams) {
      return MamiPage(title: 'Kameralar', children: [
        emptyNote('Bu modül kapalı. Ayarlar ekranından açabilirsiniz.')
      ]);
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Expanded(
                child: TextField(
                    controller: _place,
                    onSubmitted: (_) => _search(app),
                    decoration: const InputDecoration(
                        labelText: 'Şehir ya da ilçe (ör. Esenyurt, İstanbul)',
                        prefixIcon: Icon(Icons.public))),
              ),
              const SizedBox(width: 8),
              app.webcamBusy
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2)))
                  : FilledButton(
                      onPressed: () => _search(app), child: const Text('Ara')),
            ]),
          ),
          if (app.webcamError != null)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(app.webcamError!,
                        style: const TextStyle(color: Colors.orange)))),
          Expanded(
            child: FlutterMap(
              mapController: _map,
              options: const MapOptions(
                  initialCenter: LatLng(20, 10), initialZoom: 2),
              children: [
                TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.muhammedapps.mami_asistan'),
                MarkerLayer(markers: [
                  for (final c in app.webcamResults)
                    Marker(
                      point: LatLng(c.lat, c.lon),
                      width: 36,
                      height: 36,
                      child: GestureDetector(
                        onTap: () => _open(app, c),
                        child: Tooltip(
                            message: c.title,
                            child: Icon(Icons.videocam,
                                color: MamiColors.red, size: 30)),
                      ),
                    ),
                ]),
                const SimpleAttributionWidget(
                    source: Text('© OpenStreetMap katkıda bulunanlar')),
              ],
            ),
          ),
          if (app.webcamResults.isNotEmpty)
            SizedBox(
              height: 90,
              child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    for (final c in app.webcamResults)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                            avatar: const Icon(Icons.videocam, size: 16),
                            label: Text(c.title,
                                overflow: TextOverflow.ellipsis),
                            onPressed: () => _open(app, c)),
                      ),
                  ]),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
                'Kameralar Windy.com\'a kamera sahipleri tarafından '
                'paylaşılmıştır; MAMI rastgele ya da izinsiz kamera aramaz.',
                style: TextStyle(color: MamiColors.muted, fontSize: 11)),
          ),
        ]),
      ),
    );
  }
}
