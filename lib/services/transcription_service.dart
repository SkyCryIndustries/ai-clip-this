import 'dart:typed_data';

import 'package:flutter_whisper_ggml/flutter_whisper.dart';

import '../models/audio_analysis.dart';
import 'audio_chunker.dart';
import 'audio_extraction_service.dart';
import 'loudness_meter.dart';
import 'vad_model.dart';
import 'word_timing.dart';

/// Où en est la transcription, pour l'afficher à l'écran.
class TranscriptionProgress {
  const TranscriptionProgress(this.message, [this.fraction]);

  final String message;

  /// Entre 0 et 1, ou `null` si la durée est inconnue.
  final double? fraction;
}

/// Ce que l'écoute de la vidéo produit.
class TranscriptionResult {
  const TranscriptionResult({
    required this.segments,
    required this.loudness,
    required this.loudnessWindow,
  });

  final List<TranscriptSegment> segments;

  /// Volume normalisé (0 à 1), une valeur par [loudnessWindow].
  final List<double> loudness;
  final Duration loudnessWindow;
}

abstract class TranscriptionService {
  Future<TranscriptionResult> transcribe({
    String? path,
    Uint8List? bytes,
    required String videoName,
    Duration? videoDuration,
    String language = 'auto',
    void Function(TranscriptionProgress progress)? onProgress,
    void Function(TranscriptSegment segment)? onSegment,
  });
}

/// Transcription 100 % sur l'appareil avec whisper.cpp.
///
/// Pour aller vite sans rien perdre :
/// - l'audio est donné à Whisper par gros blocs (~10 min) coupés dans un
///   silence : Whisper enchaîne ses fenêtres de 30 s sans trancher de mot,
///   et ne calcule pas de vide inutile ;
/// - Silero VAD repère les passages où quelqu'un parle : les silences et
///   la musique ne sont pas envoyés au modèle, les horodatages restent
///   ceux de la vidéo.
class LocalTranscriptionService implements TranscriptionService {
  /// Whisper large-v3-turbo quantifié : environ 570 Mo, téléchargé une
  /// seule fois puis gardé sur l'appareil. C'est le modèle le plus précis
  /// disponible à cette taille (qualité proche de large-v3, bien meilleur
  /// que small en français), et il reste plus rapide que medium.
  /// Règle du projet : la qualité passe avant la vitesse.
  static const WhisperModel model = WhisperModels.largeV3TurboQ5_0;

  /// Détecteur de parole Silero (licence MIT, 0,9 Mo), embarqué dans l'app.
  static const vadAsset = 'assets/models/ggml-silero-v5.1.2.bin';

  final LocalAudioExtractionService _audioService =
      LocalAudioExtractionService();

  @override
  Future<TranscriptionResult> transcribe({
    String? path,
    Uint8List? bytes,
    required String videoName,
    Duration? videoDuration,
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
      final vadPath = await resolveVadModel(vadAsset);
      final meter = LoudnessMeter();
      final chunker = AudioChunker();
      final segments = <TranscriptSegment>[];
      var chunkStart = Duration.zero;
      var detectedLanguage = language;
      var lastText = '';

      Future<void> run(Float32List samples) async {
        if (samples.isEmpty) return;
        final offset = chunkStart;
        final length = Duration(microseconds: samples.length * 1000000 ~/ 16000);

        void report(int percent) {
          final total = videoDuration ?? Duration.zero;
          final done = offset + length * (percent / 100);
          onProgress?.call(TranscriptionProgress(
            total > Duration.zero
                ? 'Transcription : ${formatClock(done)} / ${formatClock(total)}'
                : 'Transcription : ${formatClock(done)}',
            total > Duration.zero
                ? (done.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                : null,
          ));
        }

        report(0);
        final result = await whisper.transcribe(
          samples,
          config: WhisperTranscribeConfig(
            language: detectedLanguage,
            tokenTimestamps: true,
            // La fin du bloc précédent sert de contexte : orthographe des
            // noms et ponctuation cohérentes d'un bloc à l'autre.
            initialPrompt: lastText.isEmpty ? null : lastText,
            vad: vadPath == null
                ? null
                : WhisperVadConfig(
                    modelPath: vadPath,
                    // Marge autour de chaque passage parlé : aucun début
                    // ou fin de mot n'est rogné.
                    speechPadding: const Duration(milliseconds: 250),
                    minimumSilenceDuration: const Duration(milliseconds: 500),
                  ),
          ),
          onProgress: report,
        );

        // Une fois la langue détectée, on la garde pour les blocs suivants.
        if (detectedLanguage == 'auto' && result.language.isNotEmpty) {
          detectedLanguage = result.language;
        }

        for (final segment in result.segments) {
          final text = segment.text.trim();
          if (text.isEmpty) continue;
          final start = offset + segment.start;
          final end = offset + segment.end;
          final item = TranscriptSegment(
            start: start,
            end: end,
            text: text,
            words: timeWords(
              text: text,
              start: start,
              end: end,
              tokens: [
                for (final t in segment.tokens)
                  TimedToken(t.text, offset + t.start, offset + t.end),
              ],
            ),
          );
          segments.add(item);
          onSegment?.call(item);
        }
        if (segments.isNotEmpty) {
          final tail = segments.last.text;
          lastText = tail.length > 200 ? tail.substring(tail.length - 200) : tail;
        }
        chunkStart = offset + length;
      }

      onProgress?.call(const TranscriptionProgress('Écoute de la vidéo…'));
      await for (final samples in _audioService.extractAudio(
        path: path,
        bytes: bytes,
        videoName: videoName,
      )) {
        meter.add(samples);
        for (final block in chunker.add(samples)) {
          await run(block);
        }
      }
      await run(chunker.finish());

      return TranscriptionResult(
        segments: segments,
        loudness: LoudnessMeter.normalize(meter.finish()),
        loudnessWindow: meter.window,
      );
    } finally {
      await whisper.dispose();
    }
  }
}

String formatClock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}
