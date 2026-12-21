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
  );

  const ClipLength({
    required this.label,
    required this.min,
    required this.max,
    required this.ideal,
  });

  final String label;
  final Duration min;
  final Duration max;

  /// Longueur préférée : les clips proches sont un peu mieux notés.
  final Duration ideal;

  /// Longueurs visées pour générer les extraits candidats : du minimum au
  /// maximum, en 5 paliers.
  List<Duration> get targets {
    const steps = 4;
    final span = max - min;
    return [for (var i = 0; i <= steps; i++) min + span * (i / steps)];
  }
}
