import 'dart:typed_data';

import 'analysis_mode.dart';
import 'audio_analysis.dart';
import 'clip_length.dart';
import 'video_analysis.dart';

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
  }) : assert(path != null || bytes != null);

  final String id;
  final String name;
  final DateTime importedAt;
  final String? path;
  final Uint8List? bytes;

  /// Connue une fois la vidéo ouverte dans le lecteur.
  Duration? duration;

  /// Résultat de la transcription, une fois l'analyse terminée.
  List<TranscriptSegment>? transcript;

  /// Volume normalisé mesuré pendant l'analyse (une valeur par
  /// [loudnessWindow]). Gardé pour recalculer les clips sans réécouter.
  List<double>? loudness;
  Duration loudnessWindow = const Duration(milliseconds: 500);

  /// Mouvement à l'écran (analyse rapide), une valeur par seconde.
  List<double>? motion;

  /// Type d'analyse choisi, et celui qui a produit les résultats actuels.
  AnalysisMode analysisMode = AnalysisMode.quick;
  AnalysisMode? analyzedWith;

  /// Longueur de clips choisie par l'utilisateur.
  ClipLength clipLength = ClipLength.short;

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
