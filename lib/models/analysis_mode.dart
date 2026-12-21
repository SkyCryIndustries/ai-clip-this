/// Les deux façons d'analyser une vidéo.
enum AnalysisMode {
  /// Images et sons seulement : mouvements brusques, pics de volume, rires.
  /// Pas de transcription, donc beaucoup plus rapide. Idéal pour les vidéos
  /// de chutes, de gags et de fails.
  quick(
    label: 'Rapide',
    description: 'Images et sons : chutes, gags, fails. Beaucoup plus rapide.',
  ),

  /// Écoute aussi ce qui est dit (Whisper) : pour les vidéos où la parole
  /// compte (discussions, podcasts, réactions).
  full(
    label: 'Complète',
    description: 'Comprend aussi ce qui est dit. Plus lente.',
  );

  const AnalysisMode({required this.label, required this.description});

  final String label;
  final String description;
}
