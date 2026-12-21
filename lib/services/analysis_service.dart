
import '../models/video_analysis.dart';
import '../models/audio_analysis.dart';
import '../models/scene_analysis.dart';
import 'clip_selection_service.dart';

class AnalysisService {
  final ClipSelectionService _selectionService =
      ClipSelectionService();

  VideoAnalysis combineResults({
    required VideoAnalysis video,
    required AudioAnalysis audio,
    required SceneAnalysis scenes,
    required List<ClipCandidate> candidates,
  }) {
    final selectedClips =
        _selectionService.selectTopClips(candidates);

    return VideoAnalysis(
      videoName: video.videoName,
      videoDuration: video.videoDuration,
      detectedScenes: scenes.scenes
          .map((scene) => scene.description)
          .toList(),
      transcription: audio.transcript
          .map((segment) => segment.text)
          .toList(),
      candidates: selectedClips,
      isCompleted: audio.isCompleted && scenes.isCompleted,
    );
  }
}
