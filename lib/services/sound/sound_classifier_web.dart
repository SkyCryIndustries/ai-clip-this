import 'dart:typed_data';

import 'audio_events.dart';

/// Navigateur : pas de reconnaissance des sons, l'analyse rapide se base
/// sur le volume.
class SoundClassifier {
  static Future<SoundClassifier?> create() async => null;
  Future<void> add(Float32List samples) async {}
  Future<AudioEvents?> finish() async => null;
}
