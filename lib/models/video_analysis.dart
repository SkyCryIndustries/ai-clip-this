
class VideoAnalysis {
  final String videoName;
  final Duration videoDuration;
  final List<String> detectedScenes;
  final List<String> transcription;
  final List<ClipCandidate> candidates;
  final bool isCompleted;

  const VideoAnalysis({
    required this.videoName,
    required this.videoDuration,
    this.detectedScenes = const [],
    this.transcription = const [],
    this.candidates = const [],
    this.isCompleted = false,
  });
}

class ClipCandidate {
  final Duration start;
  final Duration end;
  final double score;
  final String title;
  final String explanation;

  const ClipCandidate({
    required this.start,
    required this.end,
    required this.score,
    required this.title,
    required this.explanation,
  });
}
