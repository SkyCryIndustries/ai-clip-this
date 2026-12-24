import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../../models/audio_analysis.dart';
import '../../models/compilation.dart';
import '../../models/video_analysis.dart';
import '../../models/video_format.dart';
import '../../models/video_project.dart';
import '../export_command.dart';
import '../subtitle_builder.dart';
import 'clip_exporter_native.dart'
    if (dart.library.js_interop) 'clip_exporter_web.dart' as platform;

/// Ce qu'on veut exporter : un clip, ou une compilation de passages.
class ExportRequest {
  ExportRequest({
    required this.project,
    required this.parts,
    required this.frame,
    required this.subtitles,
    this.format = VideoFormat.vertical,
    this.isCompilation = false,
  }) : assert(parts.isNotEmpty);

  /// Un seul moment fort.
  factory ExportRequest.clip({
    required VideoProject project,
    required ClipCandidate clip,
    required FrameMode frame,
    required bool subtitles,
    VideoFormat format = VideoFormat.vertical,
  }) =>
      ExportRequest(
        project: project,
        parts: [TimeRange(clip.start, clip.end)],
        frame: frame,
        subtitles: subtitles,
        format: format,
      );

  /// Les extraits gardés d'une compilation, dans l'ordre de lecture.
  factory ExportRequest.compilation({
    required VideoProject project,
    required CompilationPlan plan,
    required FrameMode frame,
    required bool subtitles,
    VideoFormat format = VideoFormat.vertical,
  }) =>
      ExportRequest(
        project: project,
        parts: [for (final p in plan.included) TimeRange(p.start, p.end)],
        frame: frame,
        subtitles: subtitles,
        format: format,
        isCompilation: true,
      );

  final VideoProject project;
  final List<TimeRange> parts;
  final FrameMode frame;
  final VideoFormat format;

  /// Incruster les sous-titres (il faut une transcription).
  final bool subtitles;
  final bool isCompilation;

  /// Taille approximative du fichier, en Mo (12 Mbit/s + le son).
  int get estimatedMegabytes => (length.inSeconds * 1.525).round();

  Duration get length => parts.fold(Duration.zero, (s, p) => s + p.length);

  /// La vidéo source a-t-elle du son ? (mesuré pendant l'analyse)
  bool get hasAudio => project.hasAudio;

  /// Nom choisi par l'utilisateur (sans extension), ou `null`.
  String? customName;

  /// Nom proposé par défaut (sans extension).
  String get defaultName {
    final base = project.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    final safe = cleanFileName(base).replaceAll(' ', '_');
    final start = parts.first.start;
    final tag = isCompilation
        ? 'compilation_${length.inMinutes}m'
            '${length.inSeconds.remainder(60).toString().padLeft(2, '0')}s'
        : '${start.inMinutes}m'
            '${start.inSeconds.remainder(60).toString().padLeft(2, '0')}s';
    // Les deux formats d'un même clip gardent des noms différents.
    final suffix = format == VideoFormat.landscape ? '_youtube' : '';
    return '${safe.isEmpty ? 'clip' : safe}_$tag$suffix';
  }

  /// Nom du fichier exporté, sans caractères gênants.
  String get fileName {
    final chosen = cleanFileName(customName ?? '');
    return '${chosen.isEmpty ? defaultName : chosen}.mp4';
  }

  /// Fichier de sous-titres, ou `null` sans sous-titres.
  ///
  /// [only] : seulement ces passages (export par lots).
  String? buildSubtitles({List<TimeRange>? only}) {
    final parts = only ?? this.parts;
    final transcript = project.transcript ?? const <TranscriptSegment>[];
    if (!subtitles || transcript.isEmpty) return null;
    final builder = format == VideoFormat.landscape
        ? const SubtitleBuilder.landscape()
        : const SubtitleBuilder();
    if (parts.length == 1) {
      return builder.build(
        transcript: transcript,
        clipStart: parts.first.start,
        clipEnd: parts.first.end,
        width: format.width,
        height: format.height,
      );
    }
    return builder.buildForParts(
      transcript: transcript,
      parts: [for (final p in parts) (start: p.start, end: p.end)],
      width: format.width,
      height: format.height,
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

/// Exporte un clip sur l'appareil.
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

/// Ménage au démarrage : voir l'implémentation de chaque plateforme.
Future<void> cleanupExports() => platform.cleanupExports();

/// Police des sous-titres, embarquée dans l'app.
Future<Uint8List> loadSubtitleFont() async {
  final data = await rootBundle.load('assets/fonts/Montserrat-ExtraBold.ttf');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// L'utilisateur a arrêté l'export.
class ExportCancelled implements Exception {
  const ExportCancelled();
}

/// Garde un nom de fichier valide partout (Windows, Android, web) : lettres
/// de toutes les langues, chiffres, espaces, tirets et soulignés.
String cleanFileName(String name) => name
    .replaceAll(RegExp(r'\.mp4$', caseSensitive: false), '')
    .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
