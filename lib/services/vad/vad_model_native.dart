import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// Copie le modèle Silero embarqué sur le disque (whisper.cpp lit un
/// fichier). `null` si c'est impossible : la transcription se fait alors
/// sans VAD, plus lentement mais pareil.
Future<String?> resolveVadModel(String asset) async {
  try {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/${asset.split('/').last}');
    if (!file.existsSync()) {
      final data = await rootBundle.load(asset);
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    return file.path;
  } catch (_) {
    return null;
  }
}
