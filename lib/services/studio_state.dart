import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mami_core/mami_core.dart';

/// Son dört modülün ekran durumu (ekran değişse de korunur).
class StudioState {
  Mission? mission;

  Uint8List? shot;
  Size shotSize = const Size(16, 9);
  List<CoachStep> steps = const [];
  bool coachBusy = false;
  String? coachError;

  Repo? repo;
  String repoReport = '';
  String diff = '';
  String proposal = '';
  String proposalPath = '';
  String prUrl = '';
  String prBranch = '';
  String prChecks = '';
  bool codeBusy = false;
  String? codeError;

  bool creatorBusy = false;
  String? creatorError;
  final title = TextEditingController();
  final description = TextEditingController();
  final chapters = TextEditingController();
  final srt = TextEditingController();
  final vtt = TextEditingController();
}
