import 'dart:typed_data';

import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

/// Extrait la piste audio d'une vidéo en PCM 16 kHz mono (format Whisper).
class LocalAudioExtractionService {
  final PlatformMediaExtractor _extractor = PlatformMediaExtractor();

  /// [path] (Android / iOS) est préféré à [bytes] (web) : la vidéo est lue
  /// depuis le fichier sans être chargée entièrement en mémoire.
  Stream<Float32List> extractAudio({
    String? path,
    Uint8List? bytes,
    required String videoName,
  }) {
    final MediaSource source;
    if (path != null) {
      source = MediaSource.file(path);
    } else if (bytes != null) {
      source = MediaSource.bytes(
        bytes,
        name: videoName,
        mimeType: _getMimeType(videoName),
      );
    } else {
      throw ArgumentError('Il faut un chemin ou le contenu de la vidéo.');
    }

    return _extractor
        .audio(source, format: PcmFormat.speech)
        .map((chunk) => chunk.samples);
  }

  String _getMimeType(String name) {
    final extension = name.split('.').last.toLowerCase();

    switch (extension) {
      case 'webm':
        return 'video/webm';
      case 'mov':
        return 'video/quicktime';
      case 'mkv':
        return 'video/x-matroska';
      default:
        return 'video/mp4';
    }
  }
}
