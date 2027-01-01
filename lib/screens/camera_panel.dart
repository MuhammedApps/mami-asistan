import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../services/camera_control.dart';
import '../services/capture.dart';
import '../theme.dart';
import 'library_view.dart';

/// Kamera yardımcısı, uygulamanın yanındaki "xray" klasöründedir.
String xrayPath() =>
    '${File(Platform.resolvedExecutable).parent.path}/xray/xray';

/// Bilgisayarda ekranın yalnız küçük bir karesini kaplayan kamera penceresi.
/// Normal görüntü, röntgen, el efektleri ve kitaplık arasında geçiş yapılır.
class CameraPanel extends StatefulWidget {
  const CameraPanel(this.app, {super.key});
  final AppState app;

  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> {
  final _xrayAvailable = File(xrayPath()).existsSync();
  final _frame = ValueNotifier<Uint8List?>(null);
  Process? _process;
  int _run = 0;
  CameraMode _mode = CameraMode.normal;
  bool _phone = false;
  bool _mirror = false;
  bool _skeleton = false;
  bool _controls = true;
  bool _guide = true;
  // Hareketle komut yanlışlıkla çalışmasın diye kapalı başlar.
  final _effects = {
    for (final e in _effectNames.keys)
      if (e != 'komut') e
  };
  static const _effectNames = {
    'ates': 'Ateş',
    'muhur': 'Mühür',
    'kure': 'Küre',
    'patlama': 'Patlama',
    'simsek': 'Şimşek',
    'iz': 'İz',
    'ses': 'Efekt sesi',
    'komut': 'Hareketle komut',
  };
  static const _guideWidth = 200.0;
  final _library = GlobalKey<LibraryViewState>();
  bool _twoBoxes = false;
  double _size = 0.55;
  double? _side; // kullanıcının seçtiği görüntü boyutu
  String? _error;
  Offset? _position; // null: sağ alt köşe

  AppState get app => widget.app;
  CameraControl get control => app.camera;

  @override
  void initState() {
    super.initState();
    _mode = _xrayAvailable ? control.mode : CameraMode.normal;
    _phone = control.phone;
    if (app.settings.cameraSize > 0) _side = app.settings.cameraSize;
    control.addListener(_controlChanged);
    control.grab = () async => _frame.value;
    control.send = _send;
    app.link?.remoteFrame.addListener(_phoneFrame);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = true);
    unawaited(_start());
  }

  /// Düğme ya da sesli komut kipi/kaynağı değiştirdi.
  void _controlChanged() {
    final mode = _xrayAvailable ? control.mode : CameraMode.normal;
    final sourceChanged = control.phone != _phone;
    // Yardımcı zaten açıksa yalnız kip değişir; kamera kapanıp açılmaz.
    final running = _mode.helper != null && _process != null && _error == null;
    final restart = sourceChanged ||
        (mode != _mode && !(running && mode.helper != null));
    final configure = mode != _mode && !restart;
    if (sourceChanged && !control.phone) app.link?.closeRemoteCamera();
    setState(() {
      _mode = mode;
      _phone = control.phone;
    });
    if (restart) unawaited(_start());
    if (configure) _configure();
  }

  /// Telefondan yeni kare: olduğu gibi gösterilir ya da yardımcıya verilir.
  void _phoneFrame() {
    if (!_phone || !mounted) return;
    final bytes = app.link?.remoteFrame.value;
    // Yayın durunca son kare ekranda donup kalmasın.
    if (bytes == null) _frame.value = null;
    if (_mode.helper == null) {
      _frame.value = bytes;
    } else if (bytes != null && _process != null) {
      _process!.stdin
        ..writeln('frame ${bytes.length}')
        ..add(bytes);
    }
  }

  /// Önce eski süreci kapatır (kamerayı bıraksın), sonra seçili kipi açar.
  Future<void> _start({bool plainCamera = false}) async {
    final run = ++_run;
    final old = _process;
    _process = null;
    _frame.value = null;
    setState(() => _error = null);
    if (old != null) {
      old.kill();
      await old.exitCode.timeout(const Duration(seconds: 3), onTimeout: () {
        old.kill(ProcessSignal.sigkill);
        return -1;
      });
    }
    if (!mounted || run != _run) return;
    if (_phone) {
      final link = app.link;
      if (link == null || !link.hosting) {
        setState(() => _error = 'Önce Cihaz Eşleştirme bölümünden telefonu '
            'eşleştirin.');
        return;
      }
      if (link.remoteFrame.value == null) link.requestPhoneCamera();
      if (_mode.helper == null) {
        _phoneFrame();
        return;
      }
    }
    final helper = _mode.helper != null;
    try {
      final process = helper
          // Türkçe dil ayarı takip kütüphanesini bozar; dil "C" verilir.
          ? await Process.start(xrayPath(), [if (_phone) '--stdin'],
              environment: const {'LC_ALL': 'C.UTF-8'})
          : await Process.start('ffmpeg', [
              '-hide_banner', '-loglevel', 'error', '-fflags', 'nobuffer', //
              '-f', 'v4l2',
              // Sıkıştırılmış akış 30 kare verir; desteklenmezse atlanır.
              if (!plainCamera) ...[
                '-input_format', 'mjpeg', '-framerate', '30', //
                '-video_size', '1280x720',
              ],
              '-i', '/dev/video0', '-vf',
              "crop='min(iw,ih)':'min(iw,ih)',scale=640:640",
              '-q:v', '4', '-f', 'mjpeg', 'pipe:1'
            ]);
      if (!mounted || run != _run) {
        process.kill();
        return;
      }
      _process = process;
      // Yardımcının "@" ile başlayan satırları el hareketi olaylarıdır.
      var lastError = '';
      process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((line) {
        if (line.startsWith('@') && mounted && run == _run) {
          _event(line.substring(1));
        } else if (line.contains('Error') || line.contains('açılamadı')) {
          lastError = line.length > 160 ? line.substring(0, 160) : line;
        }
      });
      unawaited(process.stdin.done.then<void>((_) {}, onError: (_) {}));
      final splitter = JpegSplitter();
      var received = false;
      process.stdout.listen((chunk) {
        final frames = splitter.add(chunk);
        if (frames.isNotEmpty && mounted && run == _run) {
          received = true;
          _frame.value = frames.last;
        }
      });
      if (helper) {
        _configure();
        _phoneFrame();
      }
      unawaited(process.exitCode.then((code) {
        if (!mounted || run != _run) return;
        if (!helper && !received && !plainCamera) {
          unawaited(_start(plainCamera: true));
          return;
        }
        _frame.value = null;
        // Gerçek sebep ekranda görünsün (kod 2: kamera açılamadı).
        setState(() => _error = helper
            ? code == 2
                ? 'Kamera açılamadı. Başka bir uygulama kullanıyor olabilir.'
                : 'Kamera kipi hata verdi (kod $code).\n$lastError'
            : 'Kameraya erişilemedi (/dev/video0).');
      }));
    } on ProcessException {
      if (mounted && run == _run) {
        setState(() => _error = helper
            ? 'Kamera bileşeni çalıştırılamadı.'
            : 'Kamera için "ffmpeg" paketini kurun.');
      }
    }
  }

  void _send(String command) {
    if (_mode.helper != null) _process?.stdin.writeln(command);
  }

  void _configure() {
    _send('mode ${_mode.helper}');
    _send('mirror ${_mirror ? 1 : 0}');
    _send('skeleton ${_skeleton ? 1 : 0}');
    _send('effects ${_effects.join(',')}');
    _send('count ${_twoBoxes ? 2 : 1}');
    if (!_twoBoxes) _send('size $_size');
  }

  void _event(String event) {
    if (event == 'mouseoff') {
      app.closeCamera();
      app.toast('Fare modu kapandı.');
    } else if (event == 'nouinput') {
      setState(() => _error = 'Sanal fare açılamadı (/dev/uinput). Paketi '
          'kurduktan sonra bilgisayarı yeniden başlatın.');
    } else if (event.startsWith('act ')) {
      unawaited(app.gestureAct(event.substring(4)));
    } else if (_mode == CameraMode.effect && event == 'mute') {
      unawaited(app.stopAll());
    } else if (_mode == CameraMode.book) {
      _library.currentState?.handle(event);
    }
  }

  Future<void> _take() async {
    final bytes = _frame.value;
    if (bytes == null) return;
    try {
      final file = await widget.app.captures.saveBytes('foto.jpg', bytes);
      widget.app.attachPhoto(file);
    } catch (e) {
      if (mounted) setState(() => _error = 'Fotoğraf alınamadı: $e');
    }
  }

  @override
  void dispose() {
    _run++;
    control.removeListener(_controlChanged);
    control.grab = null;
    control.send = null;
    app.link?.remoteFrame.removeListener(_phoneFrame);
    _process?.kill();
    _frame.dispose();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cameraActive.value = false);
    super.dispose();
  }

  void _resize(double side) {
    app.settings.cameraSize = side;
    unawaited(app.settings.save());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: control,
      builder: (context, _) => LayoutBuilder(builder: (context, box) {
            if (control.full) return _fullScreen(box.biggest);
            // Rehber, sığıyorsa görüntünün yanında durur.
            final guide =
                _guide && box.maxWidth >= 260 + _guideWidth + 16
                    ? _guideWidth
                    : 0.0;
            final largest = [
              box.maxWidth - guide - 16,
              box.maxHeight - 16 - 40 - (_controls ? 110 : 8),
            ].reduce((a, b) => a < b ? a : b).clamp(200.0, double.infinity);
            final side = (_side ??
                    (box.biggest.shortestSide * 0.46).clamp(260.0, 420.0))
                .clamp(200.0, largest)
                .toDouble();
            final width = side + guide;
            final height = side + (_controls ? 200 : 48);
            final maxX =
                (box.maxWidth - width - 8).clamp(8.0, double.infinity);
            final maxY =
                (box.maxHeight - height - 8).clamp(8.0, double.infinity);
            final wanted = _position ?? Offset(maxX - 8, maxY - 40);
            final at = Offset(
                wanted.dx.clamp(8.0, maxX), wanted.dy.clamp(8.0, maxY));
            return Stack(children: [
              Positioned(
                left: at.dx,
                top: at.dy,
                width: width,
                child: _window(side, guide, at, box.maxHeight - at.dy - 8),
              ),
            ]);
          }));

  Widget _window(double side, double guide, Offset at, double maxHeight) =>
      Material(
        elevation: 12,
        color: MamiColors.background,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: MamiColors.border)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) =>
                  setState(() => _position = (_position ?? at) + d.delta),
              child: MouseRegion(
                  cursor: SystemMouseCursors.move, child: _header()),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: side,
                height: side,
                child: Stack(children: [
                  Positioned.fill(child: _view(side)),
                  Positioned(
                      right: 0, bottom: 0, child: _resizeHandle(side, at)),
                ]),
              ),
              if (guide > 0)
                SizedBox(
                    width: guide,
                    height: side,
                    child: SingleChildScrollView(child: _guideText())),
            ]),
            Flexible(
                child: SingleChildScrollView(
                    child: Column(children: _panel()))),
          ]),
        ),
      );

  /// Köşeden sürükleyince pencere büyür ya da küçülür.
  Widget _resizeHandle(double side, Offset at) => MouseRegion(
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => setState(() {
            _position = at; // sol üst köşe yerinde kalsın
            _side = side;
          }),
          onPanUpdate: (d) => setState(() => _side =
              ((_side ?? side) + (d.delta.dx + d.delta.dy) / 2)
                  .clamp(200.0, 1400.0)),
          onPanEnd: (_) => _resize(_side ?? side),
          child: const Tooltip(
            message: 'Boyutu değiştir',
            child: ColoredBox(
              color: Colors.black54,
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.open_in_full,
                    size: 18, color: Colors.white),
              ),
            ),
          ),
        ),
      );

  /// Tam ekran: görüntü solda büyük, rehber ve düğmeler sağda.
  Widget _fullScreen(Size size) {
    final panel = _controls || _guide ? 280.0 : 0.0;
    final side = (size.width - panel - 16)
        .clamp(200.0, (size.height - 56).clamp(200.0, double.infinity))
        .toDouble();
    return Material(
      color: MamiColors.background,
      child: Column(children: [
        _header(),
        Expanded(
          child: Row(children: [
            Expanded(
                child: Center(
                    child: SizedBox(
                        width: side, height: side, child: _view(side)))),
            if (panel > 0)
              SizedBox(
                  width: panel,
                  child: SingleChildScrollView(
                      child: Column(children: [
                    ..._panel(),
                    if (_guide) _guideText(),
                  ]))),
          ]),
        ),
      ]),
    );
  }

  Widget _headerButton(String tip, IconData icon, VoidCallback onPressed) =>
      IconButton(
          tooltip: tip,
          onPressed: onPressed,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          icon: Icon(icon, size: 18));

  Widget _header() => SizedBox(
        height: 40,
        child: Row(children: [
          const SizedBox(width: 10),
          Expanded(
              child: Text(_phone ? 'Telefon' : 'Kamera',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700))),
          _headerButton(
              _phone ? 'Bilgisayar kamerasına geç' : 'Telefon kamerasına geç',
              _phone ? Icons.computer : Icons.phone_android,
              () => control.set(phone: !_phone)),
          _headerButton(_guide ? 'Rehberi gizle' : 'Nasıl kullanılır?',
              Icons.help_outline, () => setState(() => _guide = !_guide)),
          if (_xrayAvailable)
            _headerButton(
                _controls ? 'Özellikleri gizle' : 'Özellikleri göster',
                _controls ? Icons.tune : Icons.tune_outlined,
                () => setState(() => _controls = !_controls)),
          if (!_controls)
            _headerButton('Fotoğraf çek', Icons.camera_alt, _take),
          _headerButton(
              control.full ? 'Küçült' : 'Tam ekran',
              control.full ? Icons.fullscreen_exit : Icons.fullscreen,
              () => control.set(full: !control.full)),
          _headerButton('Kamerayı kapat', Icons.close, app.closeCamera),
        ]),
      );

  Widget _guideText() {
    final rows = switch (_mode) {
      CameraMode.normal => const [
          'Çek: görüntüyü sohbete ekler',
          'Alttan Röntgen, Efekt ya da Kitap seçin',
        ],
      CameraMode.xray => const [
          'Yüzünüzde kafatası, elinizde kemikler görünür',
          'Fareyle sürükle: kutuyu taşı',
          'Baş + işaret parmağı birleşik: kutuyu taşı',
          'İki elle birleştir: kutuyu boyutlandır',
          'Eğlence efektidir, gerçek röntgen değildir',
        ],
      CameraMode.effect => const [
          'Açık avuç: ateş',
          'İki avuç: mühür çemberi',
          'Parmak birleştir: küre (iki elle büyür)',
          'Yumruk, sonra avuç: patlama',
          'İki işaret parmağı: şimşek',
          'Tek işaret parmağı: iz çiz',
          'Yumruğu tut: asistanı sustur',
          'Komut açıksa: başparmak çal/durdur, iki parmak ekran görüntüsü, '
              'açık el kaydır sonraki/önceki parça',
        ],
      CameraMode.mouse => const [
          'İşaret parmağı: imleci oynat',
          'Baş + işaret birleşik: tıkla (tutunca sürükle)',
          'Baş + orta parmak: sağ tık',
          'İki parmak: kaydır',
          'Yumruğu 1 sn tut: fare modundan çık',
        ],
      CameraMode.book => const [
          'Parmak birleştir: kitabı aç',
          'Açık eli yana kaydır: sayfa çevir',
          'Başparmak yukarı: özeti oku',
          'Yumruk: rafa koy',
          'Fareyle de kullanılır',
        ],
    };
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Nasıl kullanılır?',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
        for (final row in rows)
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('• $row', style: const TextStyle(fontSize: 11.5))),
        const SizedBox(height: 10),
        Text(
            'Köşeden sürükleyerek boyutlandırın.\nSesle: "röntgen aç", '
            '"efekt modu", "kitap modu", "tam ekran", "telefon kamerasına '
            'geç", "kamerayı kapat".',
            style: TextStyle(fontSize: 10.5, color: MamiColors.muted)),
      ]),
    );
  }

  List<Widget> _panel() => !_controls
      ? const []
      : [
          if (_xrayAvailable)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 4, runSpacing: 4, children: [
                for (final mode in CameraMode.values)
                  ChoiceChip(
                    label:
                        Text(mode.label, style: const TextStyle(fontSize: 11)),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    selected: _mode == mode,
                    onSelected: (_) => control.set(mode: mode),
                  ),
              ]),
            ),
          if (_mode == CameraMode.xray) _boxControls(),
          if (_mode == CameraMode.effect) _effectControls(),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
              ValueListenableBuilder<Uint8List?>(
                valueListenable: _frame,
                builder: (_, frame, _) => FilledButton.icon(
                    onPressed: frame == null ? null : _take,
                    icon: const Icon(Icons.camera_alt, size: 18),
                    label: const Text('Çek')),
              ),
              if (_phone)
                FilterChip(
                  label: const Text('Aynala'),
                  selected: _mirror,
                  onSelected: (on) {
                    setState(() => _mirror = on);
                    _send('mirror ${on ? 1 : 0}');
                  },
                ),
            ]),
          ),
        ];

  Widget _view(double side) => Stack(children: [
        Positioned.fill(child: _video(side)),
        if (_mode == CameraMode.book)
          Positioned.fill(child: LibraryView(key: _library, widget.app)),
      ]);

  Widget _effectControls() => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
          child: Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                for (final effect in _effectNames.entries)
                  FilterChip(
                    label: Text(effect.value,
                        style: const TextStyle(fontSize: 10.5)),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    selected: _effects.contains(effect.key),
                    onSelected: (on) {
                      setState(() => on
                          ? _effects.add(effect.key)
                          : _effects.remove(effect.key));
                      _send('effects ${_effects.join(',')}');
                    },
                  ),
              ]),
        ),
        TextButton(
            onPressed: () {
              setState(() => _skeleton = !_skeleton);
              _send('skeleton ${_skeleton ? 1 : 0}');
            },
            child: Text(_skeleton ? 'İskeleti gizle' : '21 noktayı göster')),
      ]);

  Widget _video(double side) => ColoredBox(
        color: Colors.black,
        child: _error != null
            ? Center(
                child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white)),
              ))
            : GestureDetector(
                // Röntgen kipinde fareyle sürükleyerek kutu taşınır.
                onPanUpdate: (d) => _send(
                    'move ${d.localPosition.dx / side} '
                    '${d.localPosition.dy / side}'),
                onTapDown: (d) => _send('move ${d.localPosition.dx / side} '
                    '${d.localPosition.dy / side}'),
                child: ValueListenableBuilder<Uint8List?>(
                  valueListenable: _frame,
                  builder: (_, frame, _) => frame == null
                      ? Center(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                              const CircularProgressIndicator(),
                              if (_phone || _mode.helper != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                    _phone
                                        ? 'Telefondan görüntü bekleniyor…\n'
                                            'Telefonda MAMI açık olmalı.'
                                        : 'Hazırlanıyor…',
                                    textAlign: TextAlign.center,
                                    style:
                                        const TextStyle(color: Colors.white)),
                              ],
                            ]))
                      // Normal görüntü yalnız ekranda aynalanır; çekilen
                      // fotoğraftaki yazılar düz kalır. Diğer kip kareleri
                      // yardımcıdan zaten aynalı gelir.
                      : Transform.flip(
                          flipX: _mode.helper == null && (!_phone || _mirror),
                          child: _FrameView(frame),
                        ),
                ),
              ),
      );

  Widget _boxControls() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: Slider(
                min: 0.2,
                max: 1,
                value: _size,
                label: 'Kutu boyutu',
                onChanged: (v) {
                  setState(() => _size = v);
                  _send('size $v');
                },
              ),
            ),
            IconButton(
                tooltip: _twoBoxes ? 'Tek kutu' : 'İki kutu',
                onPressed: () {
                  setState(() => _twoBoxes = !_twoBoxes);
                  _send('count ${_twoBoxes ? 2 : 1}');
                  if (!_twoBoxes) _send('size $_size');
                },
                icon: Icon(
                    _twoBoxes ? Icons.filter_1 : Icons.filter_2,
                    size: 20)),
          ]),
        ]),
      );
}

/// Akan kareleri çizer. Image.memory her kareyi önbelleğe koyup takılmaya
/// yol açtığı için kare burada çözülür; çözüm sürerken gelenler atlanır.
class _FrameView extends StatefulWidget {
  const _FrameView(this.bytes);
  final Uint8List bytes;

  @override
  State<_FrameView> createState() => _FrameViewState();
}

class _FrameViewState extends State<_FrameView> {
  ui.Image? _image;
  Uint8List? _next;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _decode(widget.bytes);
  }

  @override
  void didUpdateWidget(_FrameView old) {
    super.didUpdateWidget(old);
    _decode(widget.bytes);
  }

  Future<void> _decode(Uint8List bytes) async {
    _next = bytes;
    if (_busy) return;
    _busy = true;
    while (mounted && _next != null) {
      final current = _next!;
      _next = null;
      try {
        final codec = await ui.instantiateImageCodec(current);
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        if (!mounted) {
          image.dispose();
          break;
        }
        final old = _image;
        setState(() => _image = image);
        old?.dispose();
      } catch (_) {
        // Bozuk kare atlanır.
      }
    }
    _busy = false;
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
      child: RawImage(
          image: _image,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium));
}
