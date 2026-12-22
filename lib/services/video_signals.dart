/// Ce que la lecture de l'image apprend sur une vidéo.
class VideoSignals {
  const VideoSignals({
    required this.motion,
    required this.cuts,
    required this.preciseCuts,
  });

  /// Mouvement normalisé (0 à 1), une valeur par seconde.
  final List<double> motion;

  /// Moments où le plan change (début d'un nouveau plan).
  final List<Duration> cuts;

  /// `true` si les coupures sont à l'image près (lecture FFmpeg) ; `false`
  /// si elles sont déduites d'une image par seconde (navigateur).
  final bool preciseCuts;

  static const empty = VideoSignals(motion: [], cuts: [], preciseCuts: false);
}

/// Seuil de détection d'un changement de plan (score « scene » de FFmpeg,
/// 0 à 1). 0,3 attrape les vrais changements de plan sans réagir aux
/// mouvements rapides dans un même plan.
const sceneThreshold = 0.3;

/// Commande FFmpeg qui lit la vidéo une seule fois et produit :
/// - une image 64×64 en niveaux de gris par seconde ([motionFile]) ;
/// - la liste des changements de plan, à l'image près ([cutsFile]).
List<String> buildSignalsCommand({
  required String input,
  required String motionFile,
  required String cutsFile,
  List<String> decoder = const [],
  int size = 64,
}) {
  final cuts = cutsFile
      .replaceAll('\\', '/')
      .replaceAll(':', r'\:')
      .replaceAll("'", r"\'");
  return [
    '-y', '-hide_banner', '-nostdin',
    ...decoder,
    '-i', input,
    '-an', '-sn', '-dn',
    '-filter_complex',
    '[0:v]scale=$size:$size:flags=area,format=gray,split=2[m][s];'
        '[m]fps=1[mo];'
        "[s]select='gt(scene\\,$sceneThreshold)',"
        "metadata=print:file='$cuts'[sc]",
    '-map', '[mo]', '-f', 'rawvideo', motionFile,
    '-map', '[sc]', '-f', 'null', '-',
  ];
}

/// Lit les temps des changements de plan écrits par `metadata=print`.
List<Duration> parseCuts(String text) {
  final cuts = <Duration>[];
  for (final m in RegExp(r'pts_time:([0-9.]+)').allMatches(text)) {
    final seconds = double.tryParse(m.group(1)!);
    if (seconds == null || seconds <= 0) continue;
    cuts.add(Duration(microseconds: (seconds * 1e6).round()));
  }
  cuts.sort();
  return cuts;
}

/// Navigateur : déduit les changements de plan des différences entre
/// images successives (une par seconde). Un saut net, bien au-dessus du
/// mouvement habituel autour, marque un nouveau plan.
List<Duration> cutsFromDifferences(List<double> raw) {
  final cuts = <Duration>[];
  for (var i = 1; i < raw.length; i++) {
    final from = (i - 5).clamp(0, raw.length);
    final to = (i + 6).clamp(0, raw.length);
    final around = [
      for (var k = from; k < to; k++)
        if (k != i) raw[k],
    ]..sort();
    final typical = around.isEmpty ? 0.0 : around[around.length ~/ 2];
    if (raw[i] > 0.18 && raw[i] > typical * 3) {
      cuts.add(Duration(seconds: i));
    }
  }
  return cuts;
}
