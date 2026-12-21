import 'dart:typed_data';

import 'package:flutter_whisper_ggml/flutter_whisper.dart';

import '../models/audio_analysis.dart';
import 'audio_extraction_service.dart';

/// Où en est la transcription, pour l'afficher à l'écran.
class TranscriptionProgress {
  const TranscriptionProgress(this.message, [this.fraction]);

  final String message;

  /// Entre 0 et 1, ou `null` si la durée est inconnue.
  final double? fraction;
}

abstract class TranscriptionService {
  Future<List<TranscriptSegment>> transcribe({
    String? path,
    Uint8List? bytes,
    required String videoName,
    String language = 'auto',
    void Function(TranscriptionProgress progress)? onProgress,
    void Function(TranscriptSegment segment)? onSegment,
  });
}

/// Transcription 100 % sur l'appareil avec whisper.cpp.
class LocalTranscriptionService implements TranscriptionService {
  /// Modèle multilingue « small » quantifié : environ 190 Mo, téléchargé
  /// une seule fois puis gardé sur l'appareil. Bon compromis entre qualité
  /// en français et vitesse sur téléphone ("medium" fait 540 Mo et est
  /// beaucoup plus lent).
  static const WhisperModel model = WhisperModels.smallQ5_1;

  final LocalAudioExtractionService _audioService =
      LocalAudioExtractionService();

  @override
  Future<List<TranscriptSegment>> transcribe({
    String? path,
    Uint8List? bytes,
    required String videoName,
    String language = 'auto',
    void Function(TranscriptionProgress progress)? onProgress,
    void Function(TranscriptSegment segment)? onSegment,
  }) async {
    onProgress?.call(const TranscriptionProgress('Préparation du modèle…'));

    final whisper = await FlutterWhisper.loadModel(
      model: model,
      config: const WhisperModelConfig(useGpu: false),
      onDownloadProgress: (p) => onProgress?.call(TranscriptionProgress(
        'Téléchargement du modèle (une seule fois) : ${p.percent} %',
        p.fraction,
      )),
    );

    try {
      onProgress?.call(const TranscriptionProgress('Écoute de la vidéo…'));

      final audioStream = _audioService.extractAudio(
        path: path,
        bytes: bytes,
        videoName: videoName,
      );

      final List<TranscriptSegment> segments = [];

      await for (final window in whisper.transcribeStream(
        audioStream,
        window: const Duration(seconds: 5),
        config: WhisperTranscribeConfig(language: language),
      )) {
        for (final segment in window.result.segments) {
          final text = segment.text.trim();
          if (text.isEmpty) continue;

          final result = TranscriptSegment(
            start: segment.start,
            end: segment.end,
            text: text,
          );
          segments.add(result);
          onSegment?.call(result);
        }
      }

      return segments;
    } finally {
      await whisper.dispose();
    }
  }
}
