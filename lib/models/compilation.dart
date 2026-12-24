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
  CompilationPlan(this.parts, {List<ReelPart>? alternates})
      : alternates = alternates ?? [];

  final List<ReelPart> parts;

  /// Extraits déjà notés mais pas retenus, du meilleur au moins bon : la
  /// réserve pour « Remplacer ».
  final List<ReelPart> alternates;

  /// Une réserve existe-t-elle pour remplacer un extrait ?
  bool get canReplace => alternates.isNotEmpty;

  /// Remplace l'extrait [index] (décoché) par le meilleur extrait de la
  /// réserve qui ne chevauche aucun extrait de la compilation et qui ne
  /// fait pas dépasser [maxTotal]. L'extrait retiré ne revient jamais.
  /// Retourne `false` s'il n'y a rien d'adapté.
  bool replace(int index, Duration maxTotal) {
    final removed = parts[index];
    final others = [
      for (var i = 0; i < parts.length; i++)
        if (i != index) parts[i],
    ];
    final budget = maxTotal -
        others
            .where((p) => p.included)
            .fold(Duration.zero, (s, p) => s + p.length);

    ReelPart? pick;
    for (final a in alternates) {
      if (a.length > budget) continue;
      if (others.any((p) => a.start < p.end && a.end > p.start)) continue;
      pick = a;
      break;
    }
    if (pick == null) return false;

    alternates.remove(pick);
    pick.included = true;
    if (index == 0) {
      // L'extrait d'ouverture reste en tête.
      parts[0] = pick;
    } else {
      parts.removeAt(index);
      parts.add(pick);
      // Après l'ouverture : ordre de la vidéo.
      final rest = parts.sublist(1)..sort((a, b) => a.start.compareTo(b.start));
      parts.replaceRange(1, parts.length, rest);
    }
    // L'extrait refusé quitte la compilation et ne sera plus proposé.
    removed.included = false;
    return true;
  }

  List<ReelPart> get included => [
        for (final p in parts)
          if (p.included) p,
      ];

  Duration get total =>
      included.fold(Duration.zero, (sum, p) => sum + p.length);
}
