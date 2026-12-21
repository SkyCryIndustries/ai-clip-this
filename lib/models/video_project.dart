/// Une vidéo importée par l'utilisateur.
///
/// [source] est un chemin de fichier local sur Android et iOS,
/// et une URL `blob:` sur le web.
class VideoProject {
  VideoProject({
    required this.id,
    required this.name,
    required this.source,
    required this.importedAt,
    this.duration,
  });

  final String id;
  final String name;
  final String source;
  final DateTime importedAt;

  /// Connue une fois la vidéo ouverte dans le lecteur.
  Duration? duration;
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
