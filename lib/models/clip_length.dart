/// Longueur approximative des clips à proposer.
enum ClipLength {
  short(
    label: '1–2 min',
    min: Duration(minutes: 1),
    max: Duration(minutes: 2),
    ideal: Duration(seconds: 80),
  ),
  medium(
    label: '3–5 min',
    min: Duration(minutes: 3),
    max: Duration(minutes: 5),
    ideal: Duration(minutes: 4),
  ),
  long(
    label: '5–10 min',
    min: Duration(minutes: 5),
    max: Duration(minutes: 10),
    ideal: Duration(minutes: 7),
  ),
  veryLong(
    label: '10–20 min',
    min: Duration(minutes: 10),
    max: Duration(minutes: 20),
    ideal: Duration(minutes: 15),
    excerpt: Duration(seconds: 20),
    peaks: 15,
  ),
  extraLong(
    label: '20–30 min',
    min: Duration(minutes: 20),
    max: Duration(minutes: 30),
    ideal: Duration(minutes: 25),
    excerpt: Duration(seconds: 30),
    peaks: 25,
  );

  const ClipLength({
    required this.label,
    required this.min,
    required this.max,
    required this.ideal,
    this.excerpt = const Duration(seconds: 10),
    this.peaks = 3,
  });

  final String label;
  final Duration min;
  final Duration max;

  /// Longueur préférée : les clips proches sont un peu mieux notés.
  final Duration ideal;

  /// Compilation : durée d'un extrait pris dans un plan très long (jeu
  /// vidéo filmé d'une traite). Plus la vidéo est longue, plus on laisse
  /// respirer chaque extrait.
  final Duration excerpt;

  /// Nombre de temps forts qui comptent dans la note d'un clip. Avec 3 pics
  /// seulement, presque tous les passages de 20 min auraient la même note :
  /// un clip long doit être bon sur la durée.
  final int peaks;

  /// Longueurs visées pour générer les extraits candidats : du minimum au
  /// maximum, en 5 paliers.
  List<Duration> get targets {
    const steps = 4;
    final span = max - min;
    return [for (var i = 0; i <= steps; i++) min + span * (i / steps)];
  }
}

/// Format court ou long : les durées proposées à l'utilisateur.
enum LengthFormat {
  short('Format court', [ClipLength.short, ClipLength.medium, ClipLength.long]),
  long('Format long',
      [ClipLength.long, ClipLength.veryLong, ClipLength.extraLong]);

  const LengthFormat(this.label, this.lengths);

  final String label;
  final List<ClipLength> lengths;
}
