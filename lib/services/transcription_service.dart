import 'dart:typed_data';

import 'package:flutter_whisper_ggml/flutter_whisper.dart';

import '../models/audio_analysis.dart';
import 'audio_extraction_service.dart';

abstract class TranscriptionService {
  Future<List<TranscriptSegment>> transcribe({
    required Uint8List videoBytes,
    required String videoName,
    String language = 'auto',
  });
}

class LocalTranscriptionService implements TranscriptionService {
  final LocalAudioExtractionService _audioService =
      LocalAudioExtractionService();

  @override
  Future<List<TranscriptSegment>> transcribe({
    required Uint8List videoBytes,
    required String videoName,
    String language = 'auto',
  }) async {
    final whisper = await FlutterWhisper.loadModel(
      model: WhisperModels.mediumQ5_0,
      config: const WhisperModelConfig(
        useGpu: false,
      ),
    );

    try {
      final audioStream = _audioService.extractAudio(
        videoBytes: videoBytes,
        videoName: videoName,
      );

      final List<TranscriptSegment> segments = [];

      await for (final window in whisper.transcribeStream(
        audioStream,
        window: const Duration(seconds: 5),
        config: WhisperTranscribeConfig(
          language: language,
        ),
      )) {
        for (final segment in window.result.segments) {
          final text = segment.text.trim();

          if (text.isNotEmpty) {
            segments.add(
              TranscriptSegment(
                start: segment.start,
                end: segment.end,
                text: text,
              ),
            );
          }
        }
      }

      return segments;
    } finally {
      await whisper.dispose();
    }
  }
}