import 'dart:typed_data';

import '../models/analysis_mode.dart';
import '../models/audio_analysis.dart';
import 'audio_extraction_service.dart';
import 'loudness_meter.dart';
import 'media_pass/media_pass.dart';
import 'quick_analysis_service.dart';
import 'sound/audio_events.dart';
import 'sound/sound_classifier.dart';
import 'transcription_service.dart';
import 'video_signals.dart';

/// Combien de temps chaque étape a pris : affiché à la fin de l'analyse.
class AnalysisTimings {
  Duration reading = Duration.zero;
  Duration modelLoad = Duration.zero;
  Duration transcription = Duration.zero;

  /// Whisper a tourné sur la carte graphique.
  bool gpu = false;

  /// `true` : vidéo lue d'une traite par FFmpeg (rapide) ; `false` : méthode
  /// de secours, image par image.
  bool singlePass = false;

  Duration get total => reading + modelLoad + transcription;
}

class AnalysisOutput {
  const AnalysisOutput({
    required this.transcript,
    required this.loudness,
    required this.loudnessWindow,
    required this.signals,
    required this.timings,
    this.events,
  });

  /// Sons reconnus (rires…). `null` si indisponible (navigateur).
  final AudioEvents? events;

  /// `null` en analyse rapide.
  final List<TranscriptSegment>? transcript;
  final List<double> loudness;
  final Duration loudnessWindow;
  final VideoSignals signals;
  final AnalysisTimings timings;
}

/// Enchaîne les étapes d'une analyse.
///
/// Android, iOS, Windows : FFmpeg lit la vidéo **une seule fois** et en
/// tire le son, le mouvement et les changements de plan. Le navigateur (ou
/// FFmpeg en échec) passe par la méthode de secours.
Future<AnalysisOutput> runAnalysis({
  required AnalysisMode mode,
  String? path,
  Uint8List? bytes,
  required String videoName,
  required Duration videoDuration,
  void Function(TranscriptionProgress progress)? onProgress,
  void Function(TranscriptSegment segment)? onSegment,
}) async {
  final timings = AnalysisTimings();
  final watch = Stopwatch()..start();
  String clock(Duration d) => formatClock(d);

  // 1. Lecture de la vidéo.
  onProgress?.call(const TranscriptionProgress('Lecture de la vidéo…'));
  MediaPassResult? pass;
  if (path != null) {
    pass = await runMediaPass(
      path: path,
      videoDuration: videoDuration,
      onProgress: (done) => onProgress?.call(TranscriptionProgress(
        'Lecture de la vidéo : ${clock(done)} / ${clock(videoDuration)}',
        videoDuration > Duration.zero
            ? (done.inMilliseconds / videoDuration.inMilliseconds)
                .clamp(0.0, 1.0)
            : null,
      )),
    );
  }

  try {
    final meter = LoudnessMeter();
    late VideoSignals signals;
    Stream<Float32List> audio;

    if (pass != null) {
      timings.singlePass = true;
      signals = pass.signals;
      audio = pass.hasAudio ? pass.audio() : const Stream.empty();
    } else {
      // Méthode de secours : son et images lus séparément.
      try {
        final raw = await QuickAnalysisService().measureRawMotionBySeeking(
          path: path,
          bytes: bytes,
          videoName: videoName,
          videoDuration: videoDuration,
          onProgress: onProgress,
        );
        signals = VideoSignals(
          motion: QuickAnalysisService.normalizeMotion(raw),
          cuts: cutsFromDifferences(raw),
          preciseCuts: false,
        );
      } catch (_) {
        signals = VideoSignals.empty;
      }
      audio = LocalAudioExtractionService()
          .extractAudio(path: path, bytes: bytes, videoName: videoName);
    }

    // Reconnaissance des sons (rires, applaudissements…), sur le même flux.
    final classifier = await SoundClassifier.create();

    List<TranscriptSegment>? transcript;
    if (mode == AnalysisMode.quick) {
      onProgress?.call(const TranscriptionProgress('Écoute des rires et des sons…'));
      await for (final samples in audio) {
        meter.add(samples);
        await classifier?.add(samples);
      }
      timings.reading = watch.elapsed;
    } else {
      timings.reading = watch.elapsed;
      final transcribing = Stopwatch()..start();
      // Le volume est mesuré au passage, sur le même flux que Whisper.
      transcript = await LocalTranscriptionService().transcribe(
        audio: audio.asyncMap((samples) async {
          meter.add(samples);
          await classifier?.add(samples);
          return samples;
        }),
        videoDuration: videoDuration,
        onProgress: onProgress,
        onSegment: onSegment,
      );
      timings.modelLoad = LocalTranscriptionService.lastLoadTime;
      timings.transcription = transcribing.elapsed - timings.modelLoad;
      timings.gpu = LocalTranscriptionService.usingGpu;
    }

    final events = await classifier?.finish();
    return AnalysisOutput(
      events: events,
      transcript: transcript,
      loudness: LoudnessMeter.normalize(meter.finish()),
      loudnessWindow: meter.window,
      signals: signals,
      timings: timings,
    );
  } finally {
    await cleanupMediaPass();
  }
}
