import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';

import '../app_state.dart';
import '../widgets/dialogs.dart';

const _channel = MethodChannel('mami/device');

Future<bool> _save(String name, List<int> bytes) async {
  if (Platform.isAndroid) {
    return await _channel.invokeMethod<bool>('saveFile',
            {'name': name, 'bytes': Uint8List.fromList(bytes)}) ??
        false;
  }
  final target = await getSaveLocation(suggestedName: name);
  if (target == null) return false;
  await File(target.path).writeAsBytes(bytes, flush: true);
  return true;
}

/// Metni kullanıcının seçtiği yere kaydeder.
Future<bool> saveText(String name, String text) =>
    _save(name, utf8.encode(text));

Future<bool> saveBytes(String name, List<int> bytes) => _save(name, bytes);

Future<void> backupNow(BuildContext context) async {
  final app = AppScope.of(context);
  final password = await textDialog(context, 'Yedek parolası',
      hint: 'En az 6 karakter', secret: true);
  if (password == null || !context.mounted) return;
  final again = await textDialog(context, 'Parolayı yeniden yazın', secret: true);
  if (again == null) return;
  if (again != password) return app.toast('Parolalar aynı değil.');
  try {
    final bytes = await createBackup(app.stores, password);
    final day = DateTime.now().toIso8601String().substring(0, 10);
    if (await _save('mami-yedek-$day.mami', bytes)) {
      app.toast('Yedek kaydedildi.');
    }
  } catch (e) {
    app.toast('$e');
  }
}

Future<void> restoreNow(BuildContext context) async {
  final app = AppScope.of(context);
  try {
    final file = await openFile();
    if (file == null || !context.mounted) return;
    if (await file.length() > 50 * 1024 * 1024) {
      return app.toast('Dosya çok büyük.');
    }
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    final password =
        await textDialog(context, 'Yedek parolası', secret: true);
    if (password == null) return;
    final added = await app.controller.restore(bytes, password);
    app.refresh();
    app.toast('$added kayıt geri yüklendi.');
  } catch (e) {
    app.toast('$e');
  }
}
