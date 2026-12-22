import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

import 'audio_extraction_service.dart';
import 'loudness_meter.dart';
import 'motion/sequential_motion.dart';
import 'transcription_service.dart' show TranscriptionProgress;

/// Résultat de l'analyse rapide : le volume et le mouvement à l'écran.
class QuickAnalysisResult {
  const QuickAnalysisResult({
    required this.loudness,
    required this.loudnessWindow,
    required this.motion,
    required this.motionWindow,
  });

  /// Volume normalisé (0 à 1), une valeur par [loudnessWindow].
  final List<double> loudness;
  final Duration loudnessWindow;

  /// Quantité de mouvement normalisée (0 à 1), une valeur par
  /// [motionWindow]. Vide si les images n'ont pas pu être lues.
  final List<double> motion;
  final Duration motionWindow;
}

/// Analyse rapide : pas de transcription. On écoute le volume et on compare
/// des images successives (en très petite taille) pour repérer les
/// mouvements brusques. Rien ne quitte l'appareil.
class QuickAnalysisService {
  /// Une image par seconde suffit pour voir une chute ou un choc.
  static const motionWindow = Duration(seconds: 1);

  /// Les images sont réduites à cette largeur : assez pour voir le
  /// mouvement, très rapide à comparer.
  static const _frameWidth = 48;

  final PlatformMediaExtractor _extractor = PlatformMediaExtractor();
  final LocalAudioExtractionService _audio = LocalAudioExtractionService();

  Future<QuickAnalysisResult> analyze({
    String? path,
    Uint8List? bytes,
    required String videoName,
    required Duration videoDuration,
    void Function(TranscriptionProgress progress)? onProgress,
  }) async {
    // 1. Le son : lu d'une traite, sans Whisper.
    onProgress?.call(const TranscriptionProgress('Écoute du son…'));
    final meter = LoudnessMeter();
    var lastReport = Duration.zero;
    await for (final samples
        in _audio.extractAudio(path: path, bytes: bytes, videoName: videoName)) {
      meter.add(samples);
      if (videoDuration > Duration.zero &&
          meter.measured - lastReport >= const Duration(seconds: 30)) {
        lastReport = meter.measured;
        onProgress?.call(TranscriptionProgress(
          'Écoute du son…',
          (meter.measured.inMilliseconds / videoDuration.inMilliseconds)
              .clamp(0.0, 1.0),
        ));
      }
    }
    final loudness = LoudnessMeter.normalize(meter.finish());

    // 2. Les images.
    var motion = <double>[];
    try {
      motion = await _measureMotion(
        path: path,
        bytes: bytes,
        videoName: videoName,
        videoDuration: videoDuration,
        onProgress: onProgress,
      );
    } catch (_) {
      // Si les images ne peuvent pas être lues sur cet appareil, on garde
      // au moins l'analyse du son.
      motion = [];
    }

    return QuickAnalysisResult(
      loudness: loudness,
      loudnessWindow: meter.window,
      motion: motion,
      motionWindow: motionWindow,
    );
  }

  /// Nombre de lecteurs vidéo ouverts en même temps quand on va chercher
  /// les images une à une (navigateur) : chacun traite une partie de la
  /// vidéo, ce qui divise le temps sans changer les images.
  static const _parallelReaders = 4;

  Future<List<double>> _measureMotion({
    String? path,
    Uint8List? bytes,
    required String videoName,
    required Duration videoDuration,
    void Function(TranscriptionProgress progress)? onProgress,
  }) async {
    final count = videoDuration.inMilliseconds ~/ motionWindow.inMilliseconds;
    if (count < 2) return [];

    void report(int done) {
      if (done % 10 == 0 || done >= count) {
        onProgress?.call(TranscriptionProgress(
          'Analyse des images : ${done.clamp(0, count)} / $count s',
          (done / count).clamp(0.0, 1.0),
        ));
      }
    }

    // 1. Android / iOS : lecture d'une traite avec FFmpeg (le plus rapide).
    if (path != null) {
      final frames = await readGrayFramesSequentially(
        path: path,
        videoDuration: videoDuration,
        size: _frameWidth,
        onProgress: (done, _) => report(done),
      );
      if (frames != null && frames.length >= 2) {
        return normalizeMotion([
          0,
          for (var i = 1; i < frames.length; i++)
            _difference(frames[i - 1], frames[i]),
        ]);
      }
    }

    // 2. Navigateur (ou si FFmpeg échoue) : images une à une, plusieurs
    //    parties de la vidéo en même temps.
    final source = path != null
        ? MediaSource.file(path)
        : MediaSource.bytes(bytes!, name: videoName);
    final times = [for (var i = 0; i < count; i++) motionWindow * i];
    final raw = List<double>.filled(count, 0);
    var done = 0;

    final parts = _parallelReaders.clamp(1, count ~/ 2);
    final per = (count / parts).ceil();
    await Future.wait([
      for (var p = 0; p < parts; p++)
        () async {
          final first = p * per;
          final last = ((p + 1) * per).clamp(0, count) - 1;
          if (first > last) return;
          // Chaque partie relit l'image précédente pour comparer la
          // première de sa partie.
          final from = first == 0 ? 0 : first - 1;
          Uint8List? previous;
          var index = from;
          await for (final frame in _extractor.frames(
            source,
            times: times.sublist(from, last + 1),
            maxWidth: _frameWidth,
            format: MediaImageFormat.rgba,
          )) {
            final gray = _toGray(frame.bytes);
            if (previous != null) raw[index] = _difference(previous, gray);
            if (index >= first) report(++done);
            previous = gray;
            index++;
          }
        }(),
    ]);

    return normalizeMotion(raw);
  }

  /// RGBA → niveaux de gris (un octet par pixel).
  static Uint8List _toGray(Uint8List rgba) {
    final out = Uint8List(rgba.length ~/ 4);
    for (var i = 0, p = 0; p < out.length; i += 4, p++) {
      out[p] = (rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29) >> 8;
    }
    return out;
  }

  /// Différence moyenne entre deux images (0 = identiques, 1 = tout change).
  static double _difference(Uint8List a, Uint8List b) {
    final n = math.min(a.length, b.length);
    if (n == 0) return 0;
    var sum = 0;
    for (var i = 0; i < n; i++) {
      sum += (a[i] - b[i]).abs();
    }
    return sum / n / 255;
  }

  /// Comme pour le volume : 0 = mouvement habituel de la vidéo, 1 = parmi
  /// les plus brusques. Les changements de plan (presque toute l'image
  /// change d'un coup) sont un peu atténués pour ne pas passer devant les
  /// vraies actions.
  static List<double> normalizeMotion(List<double> raw) {
    final softened = [for (final v in raw) v > 0.45 ? 0.45 + (v - 0.45) * 0.3 : v];
    return LoudnessMeter.normalize(softened);
  }
}
