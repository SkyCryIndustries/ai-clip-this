import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/services/audio_chunker.dart';

/// Audio de [seconds] secondes : « parole » (sinus) partout, sauf des
/// silences aux secondes données.
Float32List _audio(int seconds, {Set<int> silentSeconds = const {}}) {
  final out = Float32List(seconds * 16000);
  for (var i = 0; i < out.length; i++) {
    final second = i ~/ 16000;
    out[i] = silentSeconds.contains(second) ? 0 : 0.5 * math.sin(i / 7);
  }
  return out;
}

void main() {
  test('coupe dans le silence le plus proche de la longueur visée', () {
    final chunker = AudioChunker(
      target: const Duration(seconds: 60),
      searchRange: const Duration(seconds: 10),
    );
    final audio = _audio(150, silentSeconds: {55, 120});
    final blocks = <Float32List>[];
    // Ajouté par petits morceaux, comme le flux audio réel.
    for (var i = 0; i < audio.length; i += 4000) {
      blocks.addAll(chunker.add(Float32List.sublistView(
          audio, i, math.min(i + 4000, audio.length))));
    }
    final last = chunker.finish();

    expect(blocks.length, 2);
    // Première coupure dans la seconde 55, deuxième dans la seconde 120.
    expect(blocks[0].length / 16000, inInclusiveRange(55, 56));
    expect((blocks[0].length + blocks[1].length) / 16000,
        inInclusiveRange(120, 121));
    // Rien n'est perdu ni dupliqué.
    expect(blocks[0].length + blocks[1].length + last.length, audio.length);
  });

  test('audio court : un seul bloc à la fin', () {
    final chunker = AudioChunker();
    final audio = _audio(30);
    expect(chunker.add(audio), isEmpty);
    expect(chunker.finish().length, audio.length);
  });
}
