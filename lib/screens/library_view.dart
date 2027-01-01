import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/pdf_reader.dart';

/// Kamera görüntüsünün üzerindeki sanal kitaplık. El hareketi olaylarıyla
/// ([handle]) ya da fareyle kullanılır. Konumlar 0-1 arasıdır.
class LibraryView extends StatefulWidget {
  const LibraryView(this.app, {super.key, this.covers});
  final AppState app;
  final CoverService? covers;

  /// Testlerde ağa çıkılmasın diye kapatılır.
  static bool online = true;

  @override
  State<LibraryView> createState() => LibraryViewState();
}

class LibraryViewState extends State<LibraryView> {
  static const _perPage = 6;
  int _shelfPage = 0;
  Book? _open;
  int _page = 0; // 0: özet, 1: notlar
  bool _busy = false;
  Offset? _pointer;
  String? _pdf;
  final _pdfKey = GlobalKey<PdfReaderState>();

  static const _classics = [
    'Suç ve Ceza - Fyodor Dostoyevski', 'Sefiller - Victor Hugo',
    'Don Kişot - Miguel de Cervantes', 'Simyacı - Paulo Coelho',
    'Küçük Prens - Antoine de Saint-Exupéry', '1984 - George Orwell',
    'Hayvan Çiftliği - George Orwell', 'Dönüşüm - Franz Kafka',
    'Kürk Mantolu Madonna - Sabahattin Ali',
    'İnce Memed - Yaşar Kemal', 'Tutunamayanlar - Oğuz Atay',
    'Saatleri Ayarlama Enstitüsü - Ahmet Hamdi Tanpınar',
    'Çalıkuşu - Reşat Nuri Güntekin', 'Savaş ve Barış - Lev Tolstoy',
    'Yabancı - Albert Camus', 'Fahrenheit 451 - Ray Bradbury',
    'Sapiens - Yuval Noah Harari', 'Nutuk - Mustafa Kemal Atatürk',
  ];

  Future<void> _addClassics() async {
    final known = {for (final b in books) b.title};
    for (final line in _classics) {
      final b = parseBookLine(line)!;
      if (!known.contains(b.title)) {
        books.add(Book(id: newId(), title: b.title, author: b.author));
      }
    }
    await app.stores.books.save();
    if (mounted) setState(() {});
  }

  Future<void> _openPdf() async {
    final file = await openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'PDF', extensions: ['pdf'])
    ]);
    if (file != null && mounted) setState(() => _pdf = file.path);
  }

  AppState get app => widget.app;
  late final _covers = widget.covers ?? CoverService();

  // Pencere kapanıp açılınca yeniden istenmesin diye sınıf düzeyinde.
  static final _images = <String, Future<Uint8List?>>{};
  static final _ideas =
      <String, Future<List<({String title, String author})>>>{};

  String get _shelfKey => books.map((b) => b.title).join('|');

  @override
  void initState() {
    super.initState();
    // Öneriler önceden hazırlanır; düğmeye basınca beklenmez.
    if (LibraryView.online && app.hasKey == true) {
      unawaited(_fetchIdeas().then((_) {}, onError: (_) {}));
    }
  }

  Future<List<({String title, String author})>> _fetchIdeas() {
    final key = _shelfKey;
    return _ideas[key] ??= () async {
      try {
        final reply = await app.controller.ask(recommendPrompt(books));
        final found = parseRecommendations(reply, books);
        if (found.isEmpty) throw const FormatException('Yanıt boş geldi.');
        for (final b in found) {
          unawaited(_coverFor(b.title, b.author));
        }
        return found;
      } catch (_) {
        _ideas.remove(key)?.ignore();
        rethrow;
      }
    }();
  }

  /// Kapak önce bellekte, sonra cihazda (şifreli) aranır.
  Future<Uint8List?> _coverFor(String title, String author) {
    if (!LibraryView.online) return Future.value(null);
    final key = '$title|$author';
    return _images[key] ??= () async {
      try {
        final name = key.codeUnits
            .fold(0x811c9dc5, (a, c) => ((a ^ c) * 0x01000193) & 0x7fffffff);
        final file =
            File('${app.stores.books.file.parent.path}/kapaklar/$name');
        final vault = app.stores.books.vault;
        final secret = await vault?.key();
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (!Vault.isSealed(bytes)) return bytes;
          if (secret != null) {
            return Uint8List.fromList(await vault!.openBytes(bytes, secret));
          }
        }
        final found = await _covers.fetch(title, author);
        if (found == null) {
          return null;
        }
        await file.parent.create(recursive: true);
        await file.writeAsBytes(secret == null
            ? found
            : await vault!.sealBytes(found, secret));
        return Uint8List.fromList(found);
      } catch (_) {
        return null;
      }
    }();
  }

  /// Gerçek kapak bulunursa o, bulunamazsa [fallback] gösterilir.
  Widget _image(String title, String author, Widget fallback,
          {double? width, double? height}) =>
      FutureBuilder<Uint8List?>(
        future: _coverFor(title, author),
        builder: (_, snapshot) => snapshot.data == null
            ? fallback
            : Image.memory(snapshot.data!,
                width: width,
                height: height,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback),
      );
  List<Book> get books => app.stores.books.items;
  int get _pages => books.isEmpty ? 1 : (books.length + _perPage - 1) ~/ _perPage;

  /// Raftaki [i]. yerin kare içindeki alanı (3 sütun, 2 satır).
  static Rect slot(int i) =>
      Rect.fromLTWH(0.05 + (i % 3) * 0.31, 0.16 + (i ~/ 3) * 0.34, 0.28, 0.31);

  /// Yardımcıdan gelen olay: "select x y", "swipe left", "thumb" ...
  void handle(String event) {
    // Bir iletişim kutusu açıkken arkadaki kitaplık el hareketiyle değişmesin.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final parts = event.split(' ');
    if (_pdf != null) {
      if (parts.first == 'swipe') {
        _pdfKey.currentState?.turn(parts.last == 'left' ? 1 : -1);
      } else if (parts.first == 'fist') {
        setState(() => _pdf = null);
      }
      return;
    }
    Offset? at() {
      final x = double.tryParse(parts.length > 1 ? parts[1] : '');
      final y = double.tryParse(parts.length > 2 ? parts[2] : '');
      return x == null || y == null || x < 0 ? null : Offset(x, y);
    }

    switch (parts.first) {
      case 'point':
        setState(() => _pointer = at());
      case 'select':
        final p = at();
        if (p != null && _open == null) _selectAt(p);
      case 'swipe':
        _turn(parts.last == 'left' ? 1 : -1);
      case 'thumb':
        if (_open != null) _summarize(read: true);
      case 'fist':
        setState(() => _open = null);
    }
  }

  void _selectAt(Offset p) {
    final first = _shelfPage * _perPage;
    for (var i = 0; i < _perPage && first + i < books.length; i++) {
      if (slot(i).contains(p)) {
        _openBook(books[first + i]);
        return;
      }
    }
  }

  void _openBook(Book book) => setState(() {
        _open = book;
        _page = 0;
      });

  void _turn(int step) => setState(() {
        if (_open != null) {
          _page = (_page + step) % 2;
        } else {
          _shelfPage = (_shelfPage + step) % _pages;
        }
      });

  Future<void> _summarize({bool read = false}) async {
    final book = _open;
    if (book == null || _busy) return;
    setState(() {
      _busy = true;
      _page = 0;
    });
    try {
      if (book.summary.isEmpty) {
        final reply = await app.controller.ask(summaryPrompt(book));
        if (reply.isEmpty) throw const FormatException('Yanıt boş geldi.');
        // "Tanımıyorum" yanıtı kaydedilmez; sonra yeniden sorulabilsin.
        if (reply.contains('tanımıyorum') && reply.length < 80) {
          app.toast(reply);
          return;
        }
        book.summary = reply;
        await app.stores.books.save();
      }
      if (read) await app.readAloud(book.summary);
    } catch (e) {
      app.toast('Özet alınamadı: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final line = await textDialog(context, 'Kitap ekle',
        hint: 'Kitap adı - Yazar');
    final book = line == null ? null : parseBookLine(line);
    if (book == null) return;
    await _save(book.title, book.author);
  }

  Future<void> _save(String title, String author) async {
    books.add(Book(id: newId(), title: title, author: author));
    await app.stores.books.save();
    if (mounted) setState(() => _shelfPage = _pages - 1);
  }

  Future<void> _recommend() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final found = await _fetchIdeas();
      if (!mounted) return;
      final chosen = await showDialog<({String title, String author})>(
          context: context,
          builder: (context) => SimpleDialog(
                title: const Text('Öneriler (dokunarak rafa ekleyin)'),
                children: [
                  for (final b in found)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, b),
                        child: Row(children: [
                          SizedBox(
                              width: 36,
                              height: 54,
                              child: _image(b.title, b.author,
                                  const Icon(Icons.menu_book),
                                  width: 36, height: 54)),
                          const SizedBox(width: 12),
                          Expanded(child: Text('${b.title} - ${b.author}')),
                        ])),
                ],
              ));
      if (chosen != null) {
        await _save(chosen.title, chosen.author);
        // Kalan öneriler yeni raf için de geçerli; yeniden istek gönderilmez.
        final rest = [
          for (final b in found)
            if (b != chosen) b
        ];
        if (rest.isNotEmpty) _ideas[_shelfKey] = Future.value(rest);
      }
    } catch (e) {
      app.toast('Öneri alınamadı: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _note() async {
    final book = _open;
    final text = await textDialog(context, 'Kitaba not ekle');
    if (book == null || text == null || text.trim().isEmpty) return;
    book.notes.add(text.trim());
    await app.stores.books.save();
    if (mounted) setState(() => _page = 1);
  }

  Future<void> _delete() async {
    final book = _open;
    if (book == null) return;
    final ok = await confirmDialog(
        context, 'Kitabı sil', '"${book.title}" ve notları silinsin mi?',
        ok: 'Sil');
    if (!ok) return;
    books.remove(book);
    await app.stores.books.save();
    if (mounted) {
      setState(() {
        _open = null;
        _shelfPage = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final side = box.biggest.shortestSide;
        return Stack(children: [
          if (_open == null) ..._shelf(side) else _reader(_open!),
          if (_busy)
            const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: LinearProgressIndicator()),
          if (_pointer case final p?)
            Positioned(
              left: p.dx * side - 9,
              top: p.dy * side - 9,
              child: const IgnorePointer(
                  child: Icon(Icons.circle_outlined,
                      size: 18, color: Colors.cyanAccent)),
            ),
          if (_pdf case final path?)
            Positioned.fill(
              child: PdfReader(path,
                  key: _pdfKey,
                  onClose: () => setState(() => _pdf = null)),
            ),
        ]);
      });

  List<Widget> _shelf(double side) {
    final first = _shelfPage * _perPage;
    return [
      Positioned(
        left: 4,
        right: 4,
        top: 2,
        child: Row(children: [
          _button(Icons.add, 'Kitap ekle', _add),
          _button(Icons.auto_awesome, 'Kitap öner', _recommend),
          _button(Icons.library_add, 'Klasikleri ekle', _addClassics),
          _button(Icons.picture_as_pdf, 'PDF kitap aç', _openPdf),
          const Spacer(),
          if (_pages > 1) ...[
            _button(Icons.chevron_left, 'Önceki raf', () => _turn(-1)),
            _button(Icons.chevron_right, 'Sonraki raf', () => _turn(1)),
          ],
        ]),
      ),
      if (books.isEmpty)
        const Center(
            child: Text('Raf boş.\nKitap ekleyin ya da öneri isteyin.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white, backgroundColor: Colors.black54))),
      for (var i = 0; i < _perPage && first + i < books.length; i++)
        Positioned(
          left: slot(i).left * side,
          top: slot(i).top * side,
          width: slot(i).width * side,
          height: slot(i).height * side,
          child: _cover(books[first + i], slot(i)),
        ),
    ];
  }

  Widget _cover(Book book, Rect area) {
    final hue = (book.title.codeUnits.fold(0, (a, b) => a + b) * 37) % 360;
    final hot = _pointer != null && area.contains(_pointer!);
    return GestureDetector(
      onTap: () => _openBook(book),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: HSLColor.fromAHSL(0.9, hue.toDouble(), 0.45, 0.28).toColor(),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
                color: hot ? Colors.cyanAccent : Colors.white24,
                width: hot ? 2 : 1)),
        child: _image(
            book.title,
            book.author,
            Padding(
              padding: const EdgeInsets.all(5),
              child: Column(children: [
                Expanded(
                    child: Center(
                        child: Text(book.title,
                            textAlign: TextAlign.center,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)))),
                Text(book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 9)),
              ]),
            ),
            width: double.infinity,
            height: double.infinity),
      ),
    );
  }

  Widget _reader(Book book) {
    final text = _page == 0
        ? (book.summary.isEmpty
            ? 'Özet için başparmağınızı kaldırın ya da ✨ düğmesine basın.'
            : '${book.summary}\n\n(Yapay zekâ özeti; hata içerebilir.)')
        : (book.notes.isEmpty
            ? 'Henüz not yok.'
            : book.notes.map((n) => '• $n').join('\n'));
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xD9001820),
        child: Column(children: [
          Row(children: [
            _button(Icons.arrow_back, 'Rafa koy',
                () => setState(() => _open = null)),
            Expanded(
                child: Text(book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700))),
            _button(Icons.auto_awesome, 'Özetle', () => _summarize()),
            _button(Icons.volume_up, 'Özeti oku',
                () => _summarize(read: true)),
            _button(Icons.note_add, 'Not ekle', _note),
            _button(Icons.delete_outline, 'Kitabı sil', _delete),
          ]),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(10),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_page == 0)
                      Center(
                          child: _image(
                              book.title, book.author, const SizedBox(),
                              width: 70, height: 104)),
                    const SizedBox(height: 8),
                    Text(text,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12)),
                  ]),
            ),
          ),
          TextButton(
              onPressed: () => _turn(1),
              child: Text(_page == 0 ? 'Notlar ›' : '‹ Özet')),
        ]),
      ),
    );
  }

  Widget _button(IconData icon, String tip, VoidCallback onPressed) =>
      IconButton(
          tooltip: tip,
          onPressed: onPressed,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(backgroundColor: Colors.black54),
          icon: Icon(icon, size: 17, color: Colors.white));
}
