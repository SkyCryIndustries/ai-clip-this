import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_litert/flutter_litert.dart';

import 'audio_events.dart';

/// Reconnaît les sons (rires, applaudissements, cris, chocs, parole) dans
/// le flux audio 16 kHz, une fenêtre de 0,975 s toutes les 0,5 s. Le calcul
/// se fait dans un fil séparé pour ne pas figer l'app.
class SoundClassifier {
  SoundClassifier._(this._interpreter, this._isolate);

  static const _frame = 15600; // 0,975 s à 16 kHz
  static const _hop = 8000; // 0,5 s
  static const window = Duration(milliseconds: 500);

  final Interpreter _interpreter;
  final IsolateInterpreter _isolate;

  final List<double> _laughter = [];
  final List<double> _applause = [];
  final List<double> _scream = [];
  final List<double> _impact = [];
  final List<double> _speech = [];

  Float32List _buffer = Float32List(0);

  /// `null` si le modèle ne peut pas être chargé sur cet appareil : on
  /// retombe alors sur le volume.
  static Future<SoundClassifier?> create() async {
    try {
      final data = await rootBundle.load('assets/models/yamnet.tflite');
      final interpreter = Interpreter.fromBuffer(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final isolate =
          await IsolateInterpreter.create(address: interpreter.address);
      return SoundClassifier._(interpreter, isolate);
    } catch (_) {
      return null;
    }
  }

  Future<void> add(Float32List samples) async {
    // Ajoute au tampon, puis traite toutes les fenêtres complètes.
    final merged = Float32List(_buffer.length + samples.length)
      ..setAll(0, _buffer)
      ..setAll(_buffer.length, samples);
    var start = 0;
    while (start + _frame <= merged.length) {
      await _classify(Float32List.sublistView(merged, start, start + _frame));
      start += _hop;
    }
    _buffer = Float32List.fromList(Float32List.sublistView(merged, start));
  }

  Future<AudioEvents?> finish() async {
    if (_buffer.isNotEmpty && _laughter.isEmpty) {
      // Vidéo très courte : une dernière fenêtre complétée par du silence.
      final padded = Float32List(_frame)..setAll(0, _buffer);
      await _classify(padded);
    }
    await _isolate.close();
    _interpreter.close();
    return AudioEvents(
      window: window,
      laughter: _laughter,
      applause: _applause,
      scream: _scream,
      impact: _impact,
      speech: _speech,
    );
  }

  Future<void> _classify(Float32List frame) async {
    final output = [List<double>.filled(521, 0)];
    await _isolate.run(frame, output);
    final p = output[0];
    double sum(List<int> ids) => ids.fold(0.0, (s, i) => s + p[i]);
    double max(List<int> ids) =>
        ids.fold(0.0, (m, i) => p[i] > m ? p[i] : m);
    _laughter.add(
        (sum(YamnetClasses.laughter) / YamnetClasses.laughterScale).clamp(0, 1));
    _applause.add(
        (max(YamnetClasses.applause) / YamnetClasses.otherScale).clamp(0, 1));
    _scream.add(
        (max(YamnetClasses.scream) / YamnetClasses.otherScale).clamp(0, 1));
    _impact.add(
        (max(YamnetClasses.impact) / YamnetClasses.otherScale).clamp(0, 1));
    _speech.add(max(YamnetClasses.speech).clamp(0, 1));
  }
}
