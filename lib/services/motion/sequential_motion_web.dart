import 'dart:typed_data';

/// Dans le navigateur, pas de lecture d'une traite : on retombe sur les
/// lectures en parallèle (voir QuickAnalysisService).
Future<List<Uint8List>?> readGrayFramesSequentially({
  required String path,
  required Duration videoDuration,
  required int size,
  void Function(int done, int total)? onProgress,
}) async =>
    null;
