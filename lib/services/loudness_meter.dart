import 'dart:math' as math;
import 'dart:typed_data';

/// Mesure le volume sonore d'un flux audio PCM, fenêtre par fenêtre.
///
/// On le branche sur le flux envoyé à Whisper : l'audio n'est donc lu
/// qu'une seule fois pour la transcription et pour le volume.
class LoudnessMeter {
  LoudnessMeter({
    this.sampleRate = 16000,
    this.window = const Duration(milliseconds: 500),
  }) : _samplesPerWindow =
            (sampleRate * window.inMicroseconds / 1000000).round();

  final int sampleRate;
  final Duration window;
  final int _samplesPerWindow;

  final List<double> _levels = [];
  double _sumSquares = 0;
  int _count = 0;

  /// Volume (RMS) de chaque fenêtre, de 0 à 1.
  List<double> get levels => List.unmodifiable(_levels);

  /// Durée d'audio déjà mesurée.
  Duration get measured => window * _levels.length;

  void add(Float32List samples) {
    for (final s in samples) {
      _sumSquares += s * s;
      _count++;
      if (_count == _samplesPerWindow) _flush();
    }
  }

  /// À appeler à la fin du flux pour garder la dernière fenêtre partielle.
  List<double> finish() {
    if (_count > 0) _flush();
    return levels;
  }

  void _flush() {
    _levels.add(math.sqrt(_sumSquares / _count).clamp(0.0, 1.0));
    _sumSquares = 0;
    _count = 0;
  }

  /// Ramène les volumes entre 0 et 1 par rapport à la vidéo elle-même :
  /// 0 = niveau habituel (médiane), 1 = parmi les 2 % les plus forts.
  /// Une vidéo calme et une vidéo bruyante sont ainsi comparables.
  static List<double> normalize(List<double> levels) {
    if (levels.isEmpty) return const [];
    final sorted = [...levels]..sort();
    final median = sorted[sorted.length ~/ 2];
    var high = sorted[((sorted.length - 1) * 0.98).round()];
    // Pic très court (moins de 2 % de la vidéo) : on prend le maximum,
    // sinon il passerait inaperçu.
    if (high - median <= 1e-6) high = sorted.last;
    final range = high - median;
    if (range <= 1e-6) return List.filled(levels.length, 0.0);
    return [for (final l in levels) ((l - median) / range).clamp(0.0, 1.0)];
  }
}
