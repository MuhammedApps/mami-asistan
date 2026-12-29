import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'lists.dart';

class PdfScreen extends StatefulWidget {
  const PdfScreen({super.key});

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  static const _prompts = {
    'Özet': 'Bu belgeyi Türkçe özetle ve önemli noktaları madde madde yaz.',
    'İçindekiler': 'Bu belgenin bölüm başlıklarını Türkçe içindekiler listesi '
        'olarak yaz.',
    'Sorular': 'Bu belge hakkında 5 soru ve kısa cevaplarını Türkçe yaz.',
  };
  final _answers = <String, String>{};
  String? _loading;
  String? _path;

  Future<void> _generate(AppState app, String tab) async {
    final doc = app.pdfDocument!;
    setState(() => _loading = tab);
    String answer;
    try {
      answer = await app.controller.ask(_prompts[tab]!, attachment: doc);
    } catch (e) {
      answer = '$e';
    }
    if (!mounted) return;
    setState(() {
      _loading = null;
      if (app.pdfDocument?.path == doc.path && answer.isNotEmpty) {
        _answers[tab] = answer;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final doc = app.pdfDocument;
    if (doc?.path != _path) {
      _path = doc?.path;
      _answers.clear();
    }
    return MamiPage(title: 'PDF Okuyucu', children: [
      FilledButton.icon(
          onPressed: app.openPdfPicker,
          icon: const Icon(Icons.picture_as_pdf),
          label: Text(doc == null ? 'Belge seç' : 'Başka belge seç')),
      const SizedBox(height: 8),
      Text(
          'PDF, DOCX, TXT, MD, CSV (en çok 14 MB). Analiz için belge Gemini\'ye '
          'gönderilir.',
          style: TextStyle(color: MamiColors.muted, fontSize: 12)),
      const SizedBox(height: 12),
      if (doc != null)
        DefaultTabController(
          length: _prompts.length,
          child: Column(children: [
            Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                  leading:
                      Icon(Icons.picture_as_pdf, color: MamiColors.red),
                  title: Text(doc.name)),
            ),
            TabBar(tabs: [for (final k in _prompts.keys) Tab(text: k)]),
            SizedBox(
              height: 340,
              child: TabBarView(children: [
                for (final k in _prompts.keys)
                  SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: _loading == k
                        ? const Center(child: CircularProgressIndicator())
                        : _answers[k] != null
                            ? SelectableText(_answers[k]!)
                            : Center(
                                child: OutlinedButton(
                                    onPressed: _loading != null
                                        ? null
                                        : () => _generate(app, k),
                                    child: Text('$k oluştur'))),
                  ),
              ]),
            ),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: () => app.askAbout(doc),
                    child: const Text('Soru Sor'))),
          ]),
        ),
    ]);
  }
}
