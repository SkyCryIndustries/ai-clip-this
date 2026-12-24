import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/models/clip_length.dart';
import 'package:ai_clip_this/services/compilation_planner.dart';
import 'package:ai_clip_this/services/video_signals.dart';

void main() {
  group('Changements de plan', () {
    test('lecture des temps écrits par FFmpeg', () {
      const text = 'frame:0    pts:92160   pts_time:6\n'
          'lavfi.scene_score=0.73\n'
          'frame:1    pts:153600  pts_time:10.5\n';
      expect(parseCuts(text),
          [const Duration(seconds: 6), const Duration(milliseconds: 10500)]);
    });

    test('navigateur : saut net = nouveau plan, mouvement continu = non', () {
      final raw = [0.0, 0.05, 0.06, 0.05, 0.6, 0.05, 0.04, 0.3, 0.32, 0.31, 0.3];
      final cuts = cutsFromDifferences(raw);
      expect(cuts, contains(const Duration(seconds: 4)));
      expect(cuts, isNot(contains(const Duration(seconds: 8))));
    });

    final sample = Platform.environment['COMPIL_SAMPLE'];
    test('une seule lecture FFmpeg : mouvement, plans et son', () async {
      final dir = Directory.systemTemp.createTempSync('signals');
      final args = [
        ...buildSignalsCommand(
          input: sample!,
          motionFile: '${dir.path}/motion.gray',
          cutsFile: '${dir.path}/cuts.txt',
        ),
        '-map', '0:a:0', '-vn', '-ac', '1', '-ar', '16000',
        '-f', 's16le', '${dir.path}/audio.s16',
      ];
      final run = await Process.run('ffmpeg', args);
      expect(run.exitCode, 0, reason: run.stderr.toString());
      final cuts = parseCuts(File('${dir.path}/cuts.txt').readAsStringSync());
      expect(cuts.map((c) => c.inSeconds), [6, 10, 18, 21]);
      expect(File('${dir.path}/motion.gray').lengthSync(), 26 * 64 * 64);
      expect(File('${dir.path}/audio.s16').lengthSync(),
          closeTo(26 * 16000 * 2, 16000));
    }, skip: sample == null ? 'vidéo de test absente' : null);
  });

  group('CompilationPlanner', () {
    const planner = CompilationPlanner();

    test('garde les meilleurs plans, le meilleur en premier', () {
      // 3 minutes, un plan toutes les 10 s. Le plan 60–70 s a un choc
      // (mouvement + bruit), le plan 120–130 s du bruit seul.
      final cuts = [for (var s = 10; s < 180; s += 10) Duration(seconds: s)];
      final motion = List.generate(180, (i) => i == 63 ? 1.0 : 0.1);
      final loudness = List.generate(
          360, (i) => (i >= 127 && i < 131) || (i >= 240 && i < 250) ? 1.0 : 0.1);

      final plan = planner.plan(
        signals: VideoSignals(motion: motion, cuts: cuts, preciseCuts: true),
        loudness: loudness,
        loudnessWindow: const Duration(milliseconds: 500),
        videoDuration: const Duration(minutes: 3),
        length: ClipLength.short,
      );

      expect(plan.parts, isNotEmpty);
      // Le plan avec le choc ouvre la compilation.
      expect(plan.parts.first.start.inSeconds, 60);
      expect(plan.parts.first.reason, contains('Chute ou choc'));
      // Durée dans la fourchette 1–2 min.
      expect(plan.total, greaterThanOrEqualTo(ClipLength.short.min));
      expect(plan.total, lessThanOrEqualTo(ClipLength.short.max));
      // Les extraits ne débordent pas sur le plan suivant.
      for (final p in plan.parts) {
        expect(p.length, lessThanOrEqualTo(const Duration(seconds: 10)));
      }
      // Après le premier : ordre chronologique.
      final rest = plan.parts.skip(1).map((p) => p.start).toList();
      expect(rest, [...rest]..sort());
    });

    test('plan très long : découpé en passages de 10 s', () {
      final plan = planner.plan(
        signals: VideoSignals(
          motion: List.generate(300, (i) => (i % 40) / 40),
          cuts: const [],
          preciseCuts: true,
        ),
        loudness: const [],
        loudnessWindow: const Duration(milliseconds: 500),
        videoDuration: const Duration(minutes: 5),
      );
      expect(plan.parts, isNotEmpty);
      for (final p in plan.parts) {
        expect(p.length, lessThanOrEqualTo(const Duration(seconds: 10)));
      }
    });

    for (final length in [ClipLength.veryLong, ClipLength.extraLong]) {
      test('compilation de ${length.label} d’une longue partie sans coupure',
          () {
        final plan = planner.plan(
          signals: VideoSignals(
              motion: List.generate(7200, (i) => (i * 37 % 101) / 101),
              cuts: const [],
              preciseCuts: true),
          loudness: List.generate(14400, (i) => (i * 53 % 97) / 97),
          loudnessWindow: const Duration(milliseconds: 500),
          videoDuration: const Duration(hours: 2),
          length: length,
        );
        expect(plan.total, greaterThanOrEqualTo(length.min));
        expect(plan.total, lessThanOrEqualTo(length.max));
        for (final p in plan.parts) {
          expect(p.length, length.excerpt);
        }
      });
    }

    test('décocher un extrait réduit la durée totale', () {
      final plan = planner.plan(
        signals: VideoSignals(
          motion: List.generate(200, (i) => (i % 7) / 7),
          cuts: [for (var s = 8; s < 200; s += 8) Duration(seconds: s)],
          preciseCuts: true,
        ),
        loudness: const [],
        loudnessWindow: const Duration(milliseconds: 500),
        videoDuration: const Duration(seconds: 200),
      );
      final before = plan.total;
      plan.parts.first.included = false;
      expect(plan.total, before - plan.parts.first.length);
    });

    test('Remplacer : meilleur extrait de la réserve, sans chevauchement', () {
      final plan = planner.plan(
        signals: VideoSignals(
          motion: List.generate(300, (i) => (i * 7 % 23) / 23),
          cuts: [for (var s = 6; s < 300; s += 6) Duration(seconds: s)],
          preciseCuts: true,
        ),
        loudness: const [],
        loudnessWindow: const Duration(milliseconds: 500),
        videoDuration: const Duration(minutes: 5),
      );
      expect(plan.canReplace, isTrue);
      final removed = plan.parts[2];
      final bestSpare = plan.alternates.first;
      removed.included = false;

      expect(plan.replace(2, ClipLength.short.max), isTrue);
      expect(plan.parts, isNot(contains(removed)));
      expect(plan.parts, contains(bestSpare));
      expect(plan.alternates, isNot(contains(bestSpare)));
      // Toujours sans chevauchement, et le premier extrait reste en tête.
      for (final a in plan.parts) {
        for (final b in plan.parts) {
          if (identical(a, b)) continue;
          expect(a.start < b.end && a.end > b.start, isFalse);
        }
      }
      final rest = plan.parts.skip(1).map((p) => p.start).toList();
      expect(rest, [...rest]..sort());
    });
  });
}