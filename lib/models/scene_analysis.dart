
class SceneAnalysis {
  final List<DetectedScene> scenes;
  final bool isCompleted;

  const SceneAnalysis({
    this.scenes = const [],
    this.isCompleted = false,
  });
}

class DetectedScene {
  final Duration start;
  final Duration end;
  final String description;
  final double confidence;

  const DetectedScene({
    required this.start,
    required this.end,
    required this.description,
    required this.confidence,
  });
}
