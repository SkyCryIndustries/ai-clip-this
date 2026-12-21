import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/models/audio_analysis.dart';
import 'package:ai_clip_this/services/export_command.dart';
import 'package:ai_clip_this/services/subtitle_builder.dart';
import 'package:ai_clip_this/services/word_timing.dart';

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  group('timeWords', () {
    test('utilise les temps des tokens et le texte de la phrase', () {
      final words = timeWords(
        text: 'Ça marche très bien',
        start: _ms(1000),
        end: _ms(3000),
        tokens: const [
          TimedToken('[_BEG_]', Duration.zero, Duration.zero),
          TimedToken(' Ã', Duration(milliseconds: 1000), Duration(milliseconds: 1100)),
          TimedToken('§a', Duration(milliseconds: 1100), Duration(milliseconds: 1300)),
          TimedToken(' marche', Duration(milliseconds: 1300), Duration(milliseconds: 1800)),
          TimedToken(' très', Duration(milliseconds: 1900), Duration(milliseconds: 2300)),
          TimedToken(' bien', Duration(milliseconds: 2300), Duration(milliseconds: 2900)),
        ],
      );
      expect(words.map((w) => w.text), ['Ça', 'marche', 'très', 'bien']);
      expect(words[0].start, _ms(1000));
      expect(words[0].end, _ms(1300));
      expect(words[3].end, _ms(2900));
    });

    test('sans tokens : temps réparti selon la longueur des mots', () {
      final words = timeWords(text: 'un deux', start: Duration.zero, end: _ms(800));
      expect(words.length, 2);
      expect(words.first.start, Duration.zero);
      expect(words.last.end, _ms(800));
      expect(words.first.end, words.last.start);
    });
  });

  group('SubtitleBuilder', () {
    const builder = SubtitleBuilder();
    final transcript = [
      TranscriptSegment(
        start: _ms(9000),
        end: _ms(12000),
        text: 'Regarde ça, c’est vraiment incroyable !',
        words: timeWords(
          text: 'Regarde ça, c’est vraiment incroyable !',
          start: _ms(9000),
          end: _ms(12000),
        ),
      ),
    ];

    test('lignes courtes, temps relatifs au début du clip', () {
      final lines = builder.lines(
        transcript: transcript,
        clipStart: _ms(10000),
        clipEnd: _ms(20000),
      );
      expect(lines, isNotEmpty);
      for (final line in lines) {
        expect(line.length, lessThanOrEqualTo(3));
        expect(line.map((w) => w.text).join(' ').length,
            lessThanOrEqualTo(18));
      }
      expect(lines.first.first.start, Duration.zero);
      // « Regarde » (avant 10 s) est hors du clip.
      expect(lines.expand((l) => l).map((w) => w.text), isNot(contains('Regarde')));
    });

    test('fichier ASS avec le mot en cours surligné', () {
      final ass = builder.build(
        transcript: transcript,
        clipStart: _ms(9000),
        clipEnd: _ms(20000),
      );
      expect(ass, contains('PlayResX: 1080'));
      expect(ass, contains('Style: Clip,Montserrat ExtraBold'));
      expect(ass, contains(r'{\c&H00F7FF&}Regarde{\c&HFFFFFF&}'));
      expect(ass, contains('Dialogue: 0,0:00:00.00,'));
    });
  });

  group('Export FFmpeg (avec le vrai FFmpeg si installé)', () {
    final hasFfmpeg = Process.runSync('which', ['ffmpeg']).exitCode == 0;
    final sample = Platform.environment['EXPORT_SAMPLE'];
    final skip = !hasFfmpeg || sample == null
        ? 'FFmpeg ou vidéo de test absents'
        : null;

    for (final frame in FrameMode.values) {
      test('${frame.label} : vidéo 1080×1920 de la bonne durée', () async {
        final dir = Directory.systemTemp.createTempSync('export');
        final ass = File('${dir.path}/subs.ass')
          ..writeAsStringSync(const SubtitleBuilder().build(
            transcript: [
              TranscriptSegment(
                start: _ms(2000),
                end: _ms(6000),
                text: 'Regarde ça, c’est vraiment incroyable !',
              ),
            ],
            clipStart: _ms(2000),
            clipEnd: _ms(12000),
          ));
        final out = Platform.environment['EXPORT_OUT'] != null
            ? '${Platform.environment['EXPORT_OUT']}/${frame.name}.mp4'
            : '${dir.path}/out.mp4';

        final args = buildExportCommand(
          input: sample!,
          output: out,
          start: _ms(2000),
          end: _ms(12000),
          frame: frame,
          encoder: VideoEncoder.x264,
          subtitlesFile: ass.path,
          fontsDir: '${Directory.current.path}/assets/fonts',
        );
        final run = await Process.run('ffmpeg', ['-hide_banner', ...args]);
        expect(run.exitCode, 0, reason: run.stderr.toString());

        final probe = await Process.run('ffprobe', [
          '-v', 'error', '-select_streams', 'v:0',
          '-show_entries', 'stream=width,height:format=duration',
          '-of', 'default=nw=1', out,
        ]);
        final info = probe.stdout.toString();
        expect(info, contains('width=1080'));
        expect(info, contains('height=1920'));
        final duration = double.parse(
            RegExp(r'duration=([\d.]+)').firstMatch(info)!.group(1)!);
        expect(duration, closeTo(10, 0.15));
      }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));
    }
  });
}
