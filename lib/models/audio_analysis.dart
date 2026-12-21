
class AudioAnalysis {
  final List<TranscriptSegment> transcript;
  final List<AudioEvent> events;
  final bool isCompleted;

  const AudioAnalysis({
    this.transcript = const [],
    this.events = const [],
    this.isCompleted = false,
  });
}

class TranscriptSegment {
  final Duration start;
  final Duration end;
  final String text;

  /// Horodatage mot par mot, pour des sous-titres synchronisés au mot près.
  /// Vide si Whisper ne l'a pas fourni.
  final List<TranscriptWord> words;

  const TranscriptSegment({
    required this.start,
    required this.end,
    required this.text,
    this.words = const [],
  });
}

/// Un mot de la transcription et le moment où il est prononcé.
class TranscriptWord {
  final Duration start;
  final Duration end;
  final String text;

  const TranscriptWord({
    required this.start,
    required this.end,
    required this.text,
  });
}

class AudioEvent {
  final Duration start;
  final Duration end;
  final String type;
  final double confidence;

  const AudioEvent({
    required this.start,
    required this.end,
    required this.type,
    required this.confidence,
  });
}
