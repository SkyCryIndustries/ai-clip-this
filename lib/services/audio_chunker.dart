import 'dart:math' as math;
import 'dart:typed_data';

/// Découpe un long audio en gros blocs pour Whisper, en coupant toujours
/// dans un silence.
///
/// Whisper lit l'audio par fenêtres de 30 s et enchaîne lui-même d'une
/// fenêtre à l'autre sans couper les mots : plus le bloc qu'on lui donne
/// est long, mieux c'est. On limite seulement la taille des blocs (10 min)
/// pour ne pas saturer la mémoire du téléphone, et on coupe là où personne
/// ne parle, pour qu'aucun mot ne soit tranché.
class AudioChunker {
  AudioChunker({
    this.sampleRate = 16000,
    this.target = const Duration(minutes: 10),
    this.searchRange = const Duration(seconds: 15),
  });

  final int sampleRate;

  /// Longueur visée d'un bloc.
  final Duration target;

  /// La coupure est cherchée dans ± [searchRange] autour de [target].
  final Duration searchRange;

  final List<Float32List> _parts = [];
  int _buffered = 0;

  int get _targetSamples => _samples(target);
  int get _rangeSamples => _samples(searchRange);
  int _samples(Duration d) => d.inMicroseconds * sampleRate ~/ 1000000;

  /// Ajoute de l'audio. Retourne les blocs complets prêts à transcrire.
  List<Float32List> add(Float32List samples) {
    _parts.add(samples);
    _buffered += samples.length;
    final ready = <Float32List>[];
    while (_buffered >= _targetSamples + _rangeSamples) {
      final all = _merge();
      final cut = quietestPoint(
        all,
        from: _targetSamples - _rangeSamples,
        to: _targetSamples + _rangeSamples,
        sampleRate: sampleRate,
      );
      ready.add(Float32List.sublistView(all, 0, cut));
      final rest = Float32List.fromList(Float32List.sublistView(all, cut));
      _parts
        ..clear()
        ..add(rest);
      _buffered = rest.length;
    }
    return ready;
  }

  /// Le dernier bloc, à la fin de l'audio (peut être vide).
  Float32List finish() {
    final all = _merge();
    _parts.clear();
    _buffered = 0;
    return all;
  }

  Float32List _merge() {
    if (_parts.length == 1) return _parts.first;
    final out = Float32List(_buffered);
    var offset = 0;
    for (final p in _parts) {
      out.setAll(offset, p);
      offset += p.length;
    }
    _parts
      ..clear()
      ..add(out);
    return out;
  }

  /// Début de la tranche de 100 ms la plus silencieuse entre [from] et [to]
  /// (en échantillons).
  static int quietestPoint(
    Float32List samples, {
    required int from,
    required int to,
    int sampleRate = 16000,
  }) {
    final step = sampleRate ~/ 10;
    final start = math.max(0, from);
    final end = math.min(samples.length - step, to);
    var best = math.min(math.max(start, 0), samples.length);
    var bestEnergy = double.infinity;
    for (var i = start; i <= end; i += step) {
      var energy = 0.0;
      for (var k = i; k < i + step; k++) {
        energy += samples[k] * samples[k];
      }
      if (energy < bestEnergy) {
        bestEnergy = energy;
        best = i;
      }
    }
    // On coupe au milieu du silence.
    return math.min(best + step ~/ 2, samples.length);
  }
}
