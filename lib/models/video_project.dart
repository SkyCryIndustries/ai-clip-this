import 'dart:typed_data';

import 'analysis_mode.dart';
import 'audio_analysis.dart';
import 'clip_length.dart';
import 'compilation.dart';
import 'edit_style.dart';
import '../services/sound/audio_events.dart';
import '../services/video_signals.dart';
import 'video_analysis.dart';
import 'video_format.dart';

/// Une vidéo importée par l'utilisateur.
///
/// Sur Android et iOS on garde le chemin du fichier ([path]) : la vidéo
/// n'est pas chargée en mémoire. Sur le web il n'y a pas de fichier, on
/// garde donc son contenu ([bytes]).
class VideoProject {
  VideoProject({
    required this.id,
    required this.name,
    required this.importedAt,
    this.path,
    this.bytes,
    this.duration,
  });

  final String id;
  final String name;
  final DateTime importedAt;
  /// Peut changer si l'utilisateur doit retrouver une vidéo déplacée.
  String? path;
  final Uint8List? bytes;

  /// Connue une fois la vidéo ouverte dans le lecteur.
  Duration? duration;

  /// Résultat de la transcription, une fois l'analyse terminée.
  List<TranscriptSegment>? transcript;

  /// Volume normalisé mesuré pendant l'analyse (une valeur par
  /// [loudnessWindow]). Gardé pour recalculer les clips sans réécouter.
  List<double>? loudness;
  Duration loudnessWindow = const Duration(milliseconds: 500);

  /// Sons reconnus pendant l'analyse (rires, applaudissements…).
  AudioEvents? events;

  /// Son « intéressant » pour la notation : rires et réactions en priorité
  /// si les sons ont été reconnus, sinon le volume.
  List<double> get scoringSound =>
      events?.highlightSound(loudness ?? const [], loudnessWindow) ??
      loudness ??
      const [];

  Duration get scoringSoundWindow => events?.window ?? loudnessWindow;

  /// Mouvement et changements de plan (lus pendant l'analyse).
  VideoSignals? signals;

  /// Le son mesuré pendant l'analyse : vide si la vidéo est muette.
  bool get hasAudio => loudness?.isNotEmpty ?? true;

  /// Séquence ou compilation.
  EditStyle editStyle = EditStyle.sequence;

  /// Format de sortie : vertical (TikTok) ou horizontal (YouTube).
  VideoFormat videoFormat = VideoFormat.vertical;

  /// Compilation proposée (montage « Compilation »).
  CompilationPlan? compilation;

  /// Type d'analyse choisi, et celui qui a produit les résultats actuels.
  AnalysisMode analysisMode = AnalysisMode.quick;
  AnalysisMode? analyzedWith;

  /// Longueur de clips choisie par l'utilisateur.
  ClipLength clipLength = ClipLength.short;
  LengthFormat lengthFormat = LengthFormat.short;

  /// Moments forts proposés, du meilleur au moins bon.
  List<ClipCandidate>? clips;
}

/// Formate une durée en `m:ss` ou `h:mm:ss`.
String formatDuration(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);
  final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
  }
  return '$minutes:$seconds';
}
