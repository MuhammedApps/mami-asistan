import 'dart:io';

import 'package:flutter/material.dart';

/// Bilgisayarda PDF kitap okuyucu (poppler). El: kaydır sayfa, yumruk kapat.
class PdfReader extends StatefulWidget {
  const PdfReader(this.path, {super.key, required this.onClose});
  final String path;
  final VoidCallback onClose;

  @override
  State<PdfReader> createState() => PdfReaderState();
}

class PdfReaderState extends State<PdfReader> {
  /// Oturum boyunca kalınan sayfa.
  static final _last = <String, int>{};
  int _page = 1;
  int _count = 0;
  MemoryImage? _image;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _page = _last[widget.path] ?? 1;
    _open();
  }

  Future<void> _open() async {
    try {
      final info = await Process.run('pdfinfo', [widget.path]);
      final m =
          RegExp(r'^Pages:\s+(\d+)', multiLine: true).firstMatch('${info.stdout}');
      _count = int.parse(m![1]!);
      await _render();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'PDF açılamadı. "poppler" paketini kurun.');
      }
    }
  }

  Future<void> _render() async {
    if (_busy) return;
    _busy = true;
    Directory? temp;
    try {
      temp = await Directory.systemTemp.createTemp('mami-pdf');
      final out = '${temp.path}/s';
      await Process.run('pdftoppm', [
        '-f', '$_page', '-l', '$_page', '-r', '90', //
        '-png', '-singlefile', widget.path, out
      ]);
      final bytes = await File('$out.png').readAsBytes();
      _last[widget.path] = _page;
      if (mounted) setState(() => _image = MemoryImage(bytes));
    } catch (_) {
      if (mounted) setState(() => _error = 'Sayfa çizilemedi.');
    } finally {
      await temp?.delete(recursive: true);
      _busy = false;
    }
  }

  void turn(int step) {
    final next = (_page + step).clamp(1, _count == 0 ? 1 : _count);
    if (next == _page || _busy) return;
    setState(() => _page = next);
    _render();
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black87,
        child: Column(children: [
          Expanded(
              child: _error != null
                  ? Center(
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.white)))
                  : _image == null
                      ? const Center(child: CircularProgressIndicator())
                      : InteractiveViewer(child: Image(image: _image!))),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                color: Colors.white,
                tooltip: 'Önceki sayfa',
                onPressed: () => turn(-1),
                icon: const Icon(Icons.chevron_left)),
            Text('$_page / $_count',
                style: const TextStyle(color: Colors.white)),
            IconButton(
                color: Colors.white,
                tooltip: 'Sonraki sayfa',
                onPressed: () => turn(1),
                icon: const Icon(Icons.chevron_right)),
            IconButton(
                color: Colors.white,
                tooltip: 'PDF kapat',
                onPressed: widget.onClose,
                icon: const Icon(Icons.close)),
          ]),
        ]),
      );
}
