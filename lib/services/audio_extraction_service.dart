import 'dart:typed_data';

import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

class LocalAudioExtractionService {
  final PlatformMediaExtractor _extractor =
      PlatformMediaExtractor();

  Stream<Float32List> extractAudio({
    required Uint8List videoBytes,
    required String videoName,
  }) {
    final source = MediaSource.bytes(
      videoBytes,
      name: videoName,
      mimeType: _getMimeType(videoName),
    );

    return _extractor
        .audio(
          source,
          format: PcmFormat.speech,
        )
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