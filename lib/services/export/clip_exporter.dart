import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../../models/audio_analysis.dart';
import '../../models/video_analysis.dart';
import '../../models/video_project.dart';
import '../export_command.dart';
import '../subtitle_builder.dart';
import 'clip_exporter_native.dart'
    if (dart.library.js_interop) 'clip_exporter_web.dart' as platform;

/// Ce qu'on veut exporter.
class ExportRequest {
  const ExportRequest({
    required this.project,
    required this.clip,
    required this.frame,
    required this.subtitles,
  });

  final VideoProject project;
  final ClipCandidate clip;
  final FrameMode frame;

  /// Incruster les sous-titres (il faut une transcription).
  final bool subtitles;

  Duration get length => clip.end - clip.start;

  /// Nom du fichier exporté, sans caractères gênants.
  String get fileName {
    final base = project.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    final safe = base
        .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final at = '${clip.start.inMinutes}m'
        '${clip.start.inSeconds.remainder(60).toString().padLeft(2, '0')}s';
    return '${safe.isEmpty ? 'clip' : safe}_$at.mp4';
  }

  /// Fichier de sous-titres, ou `null` sans sous-titres.
  String? buildSubtitles() {
    final transcript = project.transcript ?? const <TranscriptSegment>[];
    if (!subtitles || transcript.isEmpty) return null;
    return const SubtitleBuilder().build(
      transcript: transcript,
      clipStart: clip.start,
      clipEnd: clip.end,
    );
  }
}

/// Vidéo exportée : un fichier (Android, iOS) ou son contenu (web).
class ExportedClip {
  const ExportedClip({required this.fileName, this.path, this.bytes});

  final String fileName;
  final String? path;
  final Uint8List? bytes;
}

/// Exporte un clip en vertical 9:16, sur l'appareil.
abstract class ClipExporter {
  factory ClipExporter() => platform.createExporter();

  /// [onProgress] : de 0 à 1.
  Future<ExportedClip> export(
    ExportRequest request, {
    void Function(double progress)? onProgress,
  });

  Future<void> cancel();

  /// Libellé du bouton d'enregistrement (« Enregistrer dans la galerie »,
  /// « Télécharger »…).
  String get saveLabel;

  Future<void> save(ExportedClip clip);

  /// Ouvre le partage du système (TikTok, messages…). `false` si le partage
  /// n'est pas possible ici.
  Future<bool> share(ExportedClip clip);
}

/// Police des sous-titres, embarquée dans l'app.
Future<Uint8List> loadSubtitleFont() async {
  final data = await rootBundle.load('assets/fonts/Montserrat-ExtraBold.ttf');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// L'utilisateur a arrêté l'export.
class ExportCancelled implements Exception {
  const ExportCancelled();
}
