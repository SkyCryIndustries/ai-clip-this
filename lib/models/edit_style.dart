/// Comment construire la vidéo à partir des moments forts.
enum EditStyle {
  /// Un seul passage continu : le meilleur moment de la vidéo.
  sequence(
    label: 'Séquence',
    description: 'Un seul passage continu : le meilleur moment de la vidéo.',
  ),

  /// Les meilleurs petits extraits, coupés aux changements de plan, mis
  /// bout à bout. Idéal pour les compilations (fails, gags…).
  compilation(
    label: 'Compilation',
    description: 'Les meilleurs petits extraits (à chaque changement de '
        'plan), assemblés bout à bout.',
  );

  const EditStyle({required this.label, required this.description});

  final String label;
  final String description;
}
