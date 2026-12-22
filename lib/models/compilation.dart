/// Un extrait de la compilation.
class ReelPart {
  ReelPart({
    required this.start,
    required this.end,
    required this.score,
    required this.reason,
    this.included = true,
  });

  final Duration start;
  final Duration end;

  /// Note de 0 à 100.
  final double score;
  final String reason;

  /// L'utilisateur peut retirer un extrait de la compilation.
  bool included;

  Duration get length => end - start;
}

/// Compilation proposée : les extraits dans l'ordre où ils seront joués.
class CompilationPlan {
  CompilationPlan(this.parts);

  final List<ReelPart> parts;

  List<ReelPart> get included => [
        for (final p in parts)
          if (p.included) p,
      ];

  Duration get total =>
      included.fold(Duration.zero, (sum, p) => sum + p.length);
}
