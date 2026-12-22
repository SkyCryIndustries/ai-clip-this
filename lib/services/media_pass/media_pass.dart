import 'dart:typed_data';

import '../video_signals.dart';
import 'media_pass_native.dart'
    if (dart.library.js_interop) 'media_pass_web.dart' as platform;

/// Résultat d'une lecture unique de la vidéo par FFmpeg.
class MediaPassResult {
  const MediaPassResult({
    required this.audio,
    required this.hasAudio,
    required this.signals,
  });

  /// Le son en 16 kHz mono (format Whisper), lu par morceaux.
  final Stream<Float32List> Function() audio;
  final bool hasAudio;
  final VideoSignals signals;
}

/// Lit la vidéo une seule fois avec FFmpeg (Android, iOS, Windows) : son,
/// mouvement et changements de plan en même temps. `null` si ce n'est pas
/// possible ici (navigateur) ou si FFmpeg échoue : on passe alors par la
/// méthode de secours.
Future<MediaPassResult?> runMediaPass({
  required String path,
  required Duration videoDuration,
  void Function(Duration done)? onProgress,
}) =>
    platform.runMediaPass(
      path: path,
      videoDuration: videoDuration,
      onProgress: onProgress,
    );

/// Supprime les fichiers temporaires de la dernière lecture.
Future<void> cleanupMediaPass() => platform.cleanupMediaPass();
