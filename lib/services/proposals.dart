import '../models/audio_analysis.dart';
import '../models/edit_style.dart';
import '../models/video_project.dart';
import 'compilation_planner.dart';
import 'highlight_detection_service.dart';
import 'quick_analysis_service.dart';
import 'video_signals.dart';

/// Calcule les propositions (clips ou compilation) d'un projet déjà
/// analysé, sans relire la vidéo. Résultat rangé dans le projet.
void computeProposals(VideoProject project, Duration videoDuration) {
  if (project.analyzedWith == null) return;
  final segments = project.transcript ?? const <TranscriptSegment>[];
  final signals = project.signals ?? VideoSignals.empty;
  // Rires et réactions en priorité, plutôt que le simple volume.
  final sound = project.scoringSound;
  final soundWindow = project.scoringSoundWindow;

  if (project.editStyle == EditStyle.compilation) {
    project.compilation = const CompilationPlanner().plan(
      signals: signals,
      loudness: sound,
      loudnessWindow: soundWindow,
      videoDuration: videoDuration,
      transcript: segments,
      length: project.clipLength,
      events: project.events,
    );
    project.clips = [];
    return;
  }

  final detector = HighlightDetectionService();
  project.clips = segments.isEmpty
      ? detector.detectQuick(
          loudness: sound,
          loudnessWindow: soundWindow,
          motion: signals.motion,
          motionWindow: QuickAnalysisService.motionWindow,
          videoDuration: videoDuration,
          length: project.clipLength,
          events: project.events,
        )
      : detector.detect(
          transcript: segments,
          loudness: sound,
          loudnessWindow: soundWindow,
          motion: signals.motion,
          videoDuration: videoDuration,
          length: project.clipLength,
        );
}
