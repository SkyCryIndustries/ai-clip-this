/// Les sons reconnus dans la vidéo, fenêtre par fenêtre (une toutes les
/// [window]). Valeurs de 0 à 1, déjà ramenées à une échelle commune.
///
/// Reconnus par YAMNet (Google, licence Apache 2.0) : un petit modèle qui
/// identifie le *type* de son (rire, applaudissements…) sans comprendre les
/// paroles.
class AudioEvents {
  const AudioEvents({
    required this.window,
    required this.laughter,
    required this.applause,
    required this.scream,
    required this.impact,
    required this.speech,
  });

  final Duration window;

  /// Rire, fou rire, gloussement, ricanement, rire de bébé.
  final List<double> laughter;

  /// Applaudissements, acclamations.
  final List<double> applause;

  /// Cris, hurlements, exclamations criées.
  final List<double> scream;

  /// Choc, fracas, bruit sourd, objet brisé.
  final List<double> impact;

  /// Quelqu'un parle (voix off, narration…).
  final List<double> speech;

  int get length => laughter.length;

  /// Ce qui rend un passage drôle ou spectaculaire, de 0 à 1 :
  /// rires en priorité, puis applaudissements, cris et chocs. Une voix qui
  /// parle, même forte (narration), ne compte presque pas.
  List<double> highlightSound(List<double> loudness, Duration loudnessWindow) {
    return [
      for (var i = 0; i < length; i++)
        _combine(i, _loudAt(loudness, loudnessWindow, window * i)),
    ];
  }

  double _combine(int i, double loud) {
    final best = [
      laughter[i],
      applause[i] * 0.8,
      scream[i] * 0.7,
      impact[i] * 0.6,
    ].reduce((a, b) => a > b ? a : b);
    // Le volume seul n'aide que s'il ne s'agit pas de parole.
    return (best + 0.15 * loud * (1 - speech[i])).clamp(0.0, 1.0);
  }

  static double _loudAt(List<double> loudness, Duration window, Duration t) {
    if (loudness.isEmpty || window <= Duration.zero) return 0;
    final i = (t.inMilliseconds / window.inMilliseconds).floor();
    return i < loudness.length ? loudness[i] : 0;
  }

  /// Le son le plus marquant entre [start] et [end], pour l'explication.
  String? dominantLabel(Duration start, Duration end) {
    final from = (start.inMilliseconds / window.inMilliseconds).floor();
    final to = (end.inMilliseconds / window.inMilliseconds).ceil();
    double peak(List<double> v) {
      var m = 0.0;
      for (var k = from.clamp(0, v.length); k < to.clamp(0, v.length); k++) {
        if (v[k] > m) m = v[k];
      }
      return m;
    }

    final scores = {
      'Rires': peak(laughter),
      'Applaudissements': peak(applause) * 0.8,
      'Cris': peak(scream) * 0.7,
      'Choc': peak(impact) * 0.6,
    };
    final best = scores.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return best.value >= 0.5 ? best.key : null;
  }
}

/// Indices des classes YAMNet utilisées (yamnet_class_map.csv).
class YamnetClasses {
  static const laughter = [13, 14, 15, 16, 17, 18];
  static const applause = [61, 62];
  static const scream = [11];
  static const impact = [454, 460, 463, 352, 437];
  static const speech = [0, 3];

  /// Échelle : les scores de YAMNet pour un rire réel tournent autour de
  /// 0,1 à 0,4 ; on ramène 0,25 à « certain ».
  static const laughterScale = 0.25;
  static const otherScale = 0.3;
}
