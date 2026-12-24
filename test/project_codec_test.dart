import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/models/analysis_mode.dart';
import 'package:ai_clip_this/models/audio_analysis.dart';
import 'package:ai_clip_this/models/clip_length.dart';
import 'package:ai_clip_this/models/compilation.dart';
import 'package:ai_clip_this/models/edit_style.dart';
import 'package:ai_clip_this/models/video_analysis.dart';
import 'package:ai_clip_this/models/video_format.dart';
import 'package:ai_clip_this/models/video_project.dart';
import 'package:ai_clip_this/services/storage/project_codec.dart';
import 'package:ai_clip_this/services/video_signals.dart';

void main() {
  test('projet sauvegardé avant le choix du format : vertical', () {
    final json = encodeProject(VideoProject(
        id: 'a', name: 'a.mp4', importedAt: DateTime(2026)))
      ..remove('videoFormat');
    expect(decodeProject(json)!.videoFormat, VideoFormat.vertical);
  });

  test('un projet analysé se relit à l’identique', () {
    final p = VideoProject(
      id: '42',
      name: 'Fails épisode 3.mp4',
      importedAt: DateTime(2026, 12, 23, 19, 30),
      path: r'C:\Users\Moi\Vidéos\fails.mp4',
      duration: const Duration(minutes: 20),
    )
      ..analysisMode = AnalysisMode.full
      ..analyzedWith = AnalysisMode.full
      ..clipLength = ClipLength.medium
      ..lengthFormat = LengthFormat.long
      ..editStyle = EditStyle.compilation
      ..videoFormat = VideoFormat.landscape
      ..loudness = [0.1234, 0.9876]
      ..signals = const VideoSignals(
        motion: [0.5, 0.25],
        cuts: [Duration(milliseconds: 6033)],
        preciseCuts: true,
      )
      ..transcript = const [
        TranscriptSegment(
          start: Duration(seconds: 1),
          end: Duration(seconds: 3),
          text: 'Ça marche !',
          words: [
            TranscriptWord(
                start: Duration(seconds: 1),
                end: Duration(milliseconds: 1500),
                text: 'Ça'),
            TranscriptWord(
                start: Duration(milliseconds: 1500),
                end: Duration(seconds: 3),
                text: 'marche !'),
          ],
        ),
      ]
      ..clips = const [
        ClipCandidate(
          start: Duration.zero,
          end: Duration(seconds: 70),
          score: 81.5,
          title: 'Ça marche !',
          explanation: 'Réactions',
        ),
      ]
      ..compilation = CompilationPlan([
        ReelPart(
          start: const Duration(seconds: 6),
          end: const Duration(seconds: 10),
          score: 77,
          reason: 'Chute ou choc',
          included: false,
        ),
      ], alternates: [
        ReelPart(
          start: const Duration(seconds: 20),
          end: const Duration(seconds: 25),
          score: 60,
          reason: 'Rires',
        ),
      ]);

    // Passage par du texte JSON, comme sur le disque.
    final back = decodeProject(
        jsonDecode(jsonEncode(encodeProject(p))) as Map<String, dynamic>)!;

    expect(back.id, '42');
    expect(back.name, 'Fails épisode 3.mp4');
    expect(back.path, p.path);
    expect(back.duration, const Duration(minutes: 20));
    expect(back.analyzedWith, AnalysisMode.full);
    expect(back.clipLength, ClipLength.medium);
    expect(back.lengthFormat, LengthFormat.long);
    expect(back.editStyle, EditStyle.compilation);
    expect(back.videoFormat, VideoFormat.landscape);
    expect(back.loudness, [0.123, 0.988]);
    expect(back.signals!.cuts, [const Duration(milliseconds: 6033)]);
    expect(back.signals!.preciseCuts, isTrue);
    expect(back.transcript!.single.words.last.text, 'marche !');
    expect(back.clips!.single.score, 81.5);
    expect(back.compilation!.parts.single.included, isFalse);
    expect(back.compilation!.alternates.single.reason, 'Rires');
  });

  test('fichier abîmé : ignoré sans planter', () {
    expect(decodeProject({'id': 1}), isNull);
  });
}
