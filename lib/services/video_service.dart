
import '../models/video_analysis.dart';

class VideoService {
  VideoAnalysis prepareAnalysis({
    required String videoName,
    required Duration videoDuration,
  }) {
    return VideoAnalysis(
      videoName: videoName,
      videoDuration: videoDuration,
      detectedScenes: const [],
      transcription: const [],
      candidates: const [],
      isCompleted: false,
    );
  }
}
