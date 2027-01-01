import 'dart:typed_data';

import 'package:flutter/foundation.dart';

enum CameraMode {
  normal('Normal', null),
  xray('Röntgen', 'xray'),
  effect('Efekt', 'effect'),
  book('Kitap', 'book'),
  mouse('Fare', 'mouse');

  const CameraMode(this.label, this.helper);
  final String label;

  /// Yardımcı programdaki kip adı; null ise görüntü işlenmeden gösterilir.
  final String? helper;
}

/// Kamera penceresinin düğmelerle ya da sesle değiştirilen durumu.
class CameraControl extends ChangeNotifier {
  CameraMode mode = CameraMode.normal;

  /// Görüntü eşleşmiş telefondan mı geliyor?
  bool phone = false;
  bool full = false;

  /// Açık kameradan o anki kareyi verir (canlı sohbet).
  Future<Uint8List?> Function()? grab;

  /// Açık kamera yardımcısına komut satırı yollar (sesle fare).
  void Function(String line)? send;

  void set({CameraMode? mode, bool? phone, bool? full}) {
    this.mode = mode ?? this.mode;
    this.phone = phone ?? this.phone;
    this.full = full ?? this.full;
    notifyListeners();
  }
}
