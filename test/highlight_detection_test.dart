import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/models/audio_analysis.dart';
import 'package:ai_clip_this/models/clip_length.dart';
import 'package:ai_clip_this/services/highlight_detection_service.dart';
import 'package:ai_clip_this/services/loudness_meter.dart';

/// Une phrase toutes les 5 secondes, de [count] phrases.
List<TranscriptSegment> _transcript(List<String> sentences) => [
      for (var i = 0; i < sentences.length; i++)
        TranscriptSegment(
          start: Duration(seconds: i * 5),
          end: Duration(seconds: i * 5 + 5),
          text: sentences[i],
        ),
    ];

void main() {
  const window = Duration(milliseconds: 500);

  group('LoudnessMeter', () {
    test('mesure une valeur par fenêtre de 0,5 s', () {
      final meter = LoudnessMeter();
      meter.add(Float32List.fromList(List.filled(8000, 0.5))); // 0,5 s
      meter.add(Float32List.fromList(List.filled(4000, 0.0))); // 0,25 s
      final levels = meter.finish();
      expect(levels.length, 2);
      expect(levels.first, closeTo(0.5, 1e-6));
      expect(levels.last, 0);
    });

    test('normalise par rapport à la vidéo', () {
      final levels = [...List.filled(99, 0.1), 0.9]; // un seul pic bref
      final n = LoudnessMeter.normalize(levels);
      expect(n.first, 0);
      expect(n.last, 1);
    });

    test('vidéo au volume constant : aucun pic', () {
      expect(LoudnessMeter.normalize(List.filled(10, 0.3)),
          everyElement(0.0));
    });
  });

  group('HighlightDetectionService', () {
    final service = HighlightDetectionService();

    test('préfère le passage avec réactions et volume fort', () {
      final sentences = [
        for (var i = 0; i < 12; i++) 'On parle tranquillement du sujet.',
        'Regarde ça, c’est incroyable !',
        'Wow, je n’y crois pas !',
        'Haha, c’est complètement dingue !',
        for (var i = 0; i < 12; i++) 'On continue calmement.',
      ];
      final transcript = _transcript(sentences);
      final duration = transcript.last.end;

      // Volume fort pendant les phrases 12 à 14 (60 s à 75 s).
      final loudness = List.generate(
        duration.inMilliseconds ~/ window.inMilliseconds,
        (i) => (i >= 120 && i < 150) ? 1.0 : 0.05,
      );

      final clips = service.detect(
        transcript: transcript,
        loudness: loudness,
        loudnessWindow: window,
        videoDuration: duration,
      );

      expect(clips, isNotEmpty);
      final best = clips.first;
      expect(best.start, lessThanOrEqualTo(const Duration(seconds: 60)));
      expect(best.end, greaterThanOrEqualTo(const Duration(seconds: 75)));
    });

    for (final length in ClipLength.values) {
      test('clips de ${length.label} : bonne durée, sans chevauchement', () {
        // 20 minutes de parole.
        final transcript =
            _transcript(List.filled(240, 'Une phrase normale, sans plus.'));
        final clips = service.detect(
          transcript: transcript,
          loudness: const [],
          loudnessWindow: window,
          videoDuration: transcript.last.end,
          length: length,
        );
        expect(clips, isNotEmpty);
        expect(clips.length, lessThanOrEqualTo(5));
        for (final c in clips) {
          final d = c.end - c.start;
          expect(d, greaterThanOrEqualTo(length.min));
          expect(d, lessThanOrEqualTo(length.max));
        }
        for (final a in clips) {
          for (final b in clips) {
            if (identical(a, b)) continue;
            expect(a.start < b.end && a.end > b.start, isFalse);
          }
        }
      });
    }

    test('vidéo plus courte que la longueur choisie : aucun clip', () {
      final transcript = _transcript(List.filled(24, 'Phrase.')); // 2 min
      final clips = service.detect(
        transcript: transcript,
        loudness: const [],
        loudnessWindow: window,
        videoDuration: transcript.last.end,
        length: ClipLength.long,
      );
      expect(clips, isEmpty);
    });

    test('« fou » ne compte pas dans « foule »', () {
      final calm = service.detect(
        transcript: _transcript(List.filled(16, 'La foule avance.')),
        loudness: const [],
        loudnessWindow: window,
        videoDuration: const Duration(seconds: 80),
      );
      final excited = service.detect(
        transcript: _transcript(List.filled(16, 'Il est fou.')),
        loudness: const [],
        loudnessWindow: window,
        videoDuration: const Duration(seconds: 80),
      );
      expect(excited.first.score, greaterThan(calm.first.score));
    });

    test('sans parole : clips trouvés au volume seul', () {
      const duration = Duration(seconds: 120);
      final loudness = List.generate(
        240,
        (i) => (i >= 160 && i < 180) ? 1.0 : 0.0, // pic vers 80-90 s
      );
      final clips = service.detect(
        transcript: const [],
        loudness: loudness,
        loudnessWindow: window,
        videoDuration: duration,
      );
      expect(clips, isNotEmpty);
      // Le meilleur clip contient le pic de volume.
      final best = clips.first;
      expect(best.start, lessThan(const Duration(seconds: 90)));
      expect(best.end, greaterThan(const Duration(seconds: 80)));
    });

    test('vidéo trop courte : aucun clip', () {
      final clips = service.detect(
        transcript: _transcript(['Bonjour !']),
        loudness: const [],
        loudnessWindow: window,
        videoDuration: const Duration(seconds: 50),
      );
      expect(clips, isEmpty);
    });
  });

  group('Analyse rapide (images + sons)', () {
    final service = HighlightDetectionService();
    const second = Duration(seconds: 1);

    test('trouve la chute : mouvement brusque suivi d’un bruit fort', () {
      const duration = Duration(minutes: 5);
      // Chute à 3:20 (200 s), bruit/rires juste après.
      final motion = List.generate(300, (i) => i == 200 ? 1.0 : 0.05);
      final loudness =
          List.generate(600, (i) => (i >= 401 && i < 410) ? 1.0 : 0.05);

      final clips = service.detectQuick(
        loudness: loudness,
        loudnessWindow: window,
        motion: motion,
        motionWindow: second,
        videoDuration: duration,
      );

      expect(clips, isNotEmpty);
      final best = clips.first;
      expect(best.start, lessThanOrEqualTo(const Duration(seconds: 200)));
      expect(best.end, greaterThan(const Duration(seconds: 202)));
      expect(best.explanation, contains('Chute ou choc'));
    });

    test('sans images lisibles : se base sur le son', () {
      const duration = Duration(minutes: 3);
      final loudness =
          List.generate(360, (i) => (i >= 200 && i < 210) ? 1.0 : 0.0);
      final clips = service.detectQuick(
        loudness: loudness,
        loudnessWindow: window,
        motion: const [],
        motionWindow: second,
        videoDuration: duration,
      );
      expect(clips, isNotEmpty);
      expect(clips.first.start, lessThan(const Duration(seconds: 105)));
      expect(clips.first.end, greaterThan(const Duration(seconds: 100)));
    });

    test('format long : préfère un passage bon sur la durée', () {
      // 2 h de jeu : 4 gros pics au début, puis 25 minutes d'action
      // régulière (un pic par minute) à partir de 1 h.
      const duration = Duration(hours: 2);
      final peaks = {
        for (var i = 0; i < 4; i++) 60 + i * 20,
        for (var i = 0; i < 25; i++) 3600 + i * 60,
      };
      final motion = List.generate(7200, (i) => peaks.contains(i) ? 1.0 : 0.1);
      final loudness =
          List.generate(14400, (i) => peaks.contains(i ~/ 2) ? 1.0 : 0.1);
      final clips = service.detectQuick(
        loudness: loudness,
        loudnessWindow: window,
        motion: motion,
        motionWindow: second,
        videoDuration: duration,
        length: ClipLength.extraLong,
      );
      expect(clips.first.start.inMinutes, inInclusiveRange(55, 65));
    });

    for (final length in ClipLength.values) {
      test('clips de ${length.label} : bonne durée', () {
        const duration = Duration(minutes: 30);
        final clips = service.detectQuick(
          loudness: List.generate(3600, (i) => (i % 50) / 50),
          loudnessWindow: window,
          motion: List.generate(1800, (i) => (i % 37) / 37),
          motionWindow: second,
          videoDuration: duration,
          length: length,
        );
        expect(clips, isNotEmpty);
        for (final c in clips) {
          final d = c.end - c.start;
          expect(d, greaterThanOrEqualTo(length.min));
          expect(d, lessThanOrEqualTo(length.max));
        }
      });
    }
  });
}