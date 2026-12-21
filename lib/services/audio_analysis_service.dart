
import '../models/audio_analysis.dart';

class AudioAnalysisService {
  AudioAnalysis createAnalysis({
    required List<TranscriptSegment> transcript,
    required List<AudioEvent> events,
  }) {
    return AudioAnalysis(
      transcript: transcript,
      events: events,
      isCompleted: true,
    );
  }

  List<AudioEvent> detectVolumeEvents({
    required List<double> volumeLevels,
    required Duration interval,
    double threshold = 0.75,
  }) {
    final events = <AudioEvent>[];

    for (int i = 0; i < volumeLevels.length; i++) {
      final volume = volumeLevels[i].clamp(0.0, 1.0);

      if (volume >= threshold) {
        final start = interval * i;

        events.add(
          AudioEvent(
            start: start,
            end: start + interval,
            type: 'volume_peak',
            confidence: volume,
          ),
        );
      }
    }

    return events;
  }
}
