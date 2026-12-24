import '../models/compilation.dart';

/// Les extraits choisis mis bout à bout : fait le lien entre le temps de la
/// compilation et le temps de la vidéo d'origine.
class PreviewTimeline {
  PreviewTimeline(List<ReelPart> parts) : parts = List.unmodifiable(parts);

  final List<ReelPart> parts;

  late final Duration total =
      parts.fold(Duration.zero, (sum, p) => sum + p.length);

  /// Moment de la compilation où commence l'extrait [index].
  Duration startOf(int index) =>
      parts.take(index).fold(Duration.zero, (sum, p) => sum + p.length);

  /// Temps de la compilation quand la vidéo d'origine est à [source] dans
  /// l'extrait [index].
  Duration toPreview(int index, Duration source) {
    final part = parts[index];
    var inside = source - part.start;
    if (inside < Duration.zero) inside = Duration.zero;
    if (inside > part.length) inside = part.length;
    return startOf(index) + inside;
  }

  /// Extrait et temps de la vidéo d'origine pour [position] dans la
  /// compilation.
  (int, Duration) toSource(Duration position) {
    var before = Duration.zero;
    for (final (i, p) in parts.indexed) {
      if (position < before + p.length || i == parts.length - 1) {
        var inside = position - before;
        if (inside < Duration.zero) inside = Duration.zero;
        if (inside > p.length) inside = p.length;
        return (i, p.start + inside);
      }
      before += p.length;
    }
    return (0, Duration.zero);
  }
}
