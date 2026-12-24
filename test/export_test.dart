import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/models/audio_analysis.dart';
import 'package:ai_clip_this/models/video_format.dart';
import 'package:ai_clip_this/models/video_project.dart';
import 'package:ai_clip_this/services/export/clip_exporter.dart'
    show ExportRequest, cleanFileName;
import 'package:ai_clip_this/services/export_command.dart';
import 'package:ai_clip_this/services/subtitle_builder.dart';
import 'package:ai_clip_this/services/word_timing.dart';

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  test('nom de fichier choisi : caractères gênants retirés', () {
    expect(cleanFileName('Mes  fails : épisode #3 !.mp4'), 'Mes fails épisode 3');
    expect(cleanFileName('   '), '');
  });

  test('les deux formats ont des noms de fichier différents', () {
    ExportRequest request(VideoFormat f) => ExportRequest(
          project: VideoProject(
              id: 'x', name: 'partie.mp4', importedAt: DateTime(2026)),
          parts: [TimeRange(_ms(60000), _ms(120000))],
          frame: FrameMode.crop,
          subtitles: false,
          format: f,
        );
    expect(request(VideoFormat.vertical).fileName, 'partie_1m00s.mp4');
    expect(request(VideoFormat.landscape).fileName, 'partie_1m00s_youtube.mp4');
  });

  test('source 16:9 : rien à recadrer pour YouTube', () {
    expect(VideoFormat.landscape.matches(16 / 9), isTrue);
    expect(VideoFormat.landscape.matches(1366 / 768), isTrue);
    expect(VideoFormat.landscape.matches(9 / 16), isFalse);
    expect(VideoFormat.landscape.matches(21 / 9), isFalse);
    expect(VideoFormat.vertical.matches(16 / 9), isFalse);
    expect(VideoFormat.vertical.matches(null), isFalse);
  });

  test('grosse compilation : lots de 8, dans l’ordre, chemins protégés', () {
    final parts = [
      for (var i = 0; i < 20; i++) TimeRange(_ms(i * 1000), _ms(i * 1000 + 500)),
    ];
    final batches = batchParts(parts);
    expect(batches.map((b) => b.length), [8, 8, 4]);
    expect(batches.expand((b) => b), parts);
    expect(batchParts(parts.sublist(0, 8)).length, 1);
    expect(joinList([r"C:\Users\L'ami\0.mov"]),
        r"file 'C:/Users/L'\''ami/0.mov'");
  });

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
          parts: [TimeRange(_ms(2000), _ms(12000))],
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

    for (final frame in FrameMode.values) {
      test('YouTube, ${frame.label} : vidéo 1920×1080', () async {
        final dir = Directory.systemTemp.createTempSync('landscape');
        final request = ExportRequest(
          project: VideoProject(
              id: 'x', name: 'partie.mp4', importedAt: DateTime(2026))
            ..transcript = [
              TranscriptSegment(
                start: _ms(2000),
                end: _ms(6000),
                text: 'Regarde ça, c’est vraiment incroyable ce qui vient de '
                    'se passer dans cette partie !',
              ),
            ],
          parts: [TimeRange(_ms(2000), _ms(6000)), TimeRange(_ms(9000), _ms(11000))],
          frame: frame,
          subtitles: true,
          format: VideoFormat.landscape,
        );
        final ass = File('${dir.path}/subs.ass')
          ..writeAsStringSync(request.buildSubtitles()!);
        final out = Platform.environment['EXPORT_OUT'] != null
            ? '${Platform.environment['EXPORT_OUT']}/yt_${frame.name}.mp4'
            : '${dir.path}/out.mp4';
        final run = await Process.run('ffmpeg', [
          '-hide_banner',
          ...buildExportCommand(
            input: sample!,
            output: out,
            parts: request.parts,
            frame: request.frame,
            encoder: VideoEncoder.x264,
            subtitlesFile: ass.path,
            fontsDir: '${Directory.current.path}/assets/fonts',
            width: request.format.width,
            height: request.format.height,
          ),
        ]);
        expect(run.exitCode, 0, reason: run.stderr.toString());
        final probe = await Process.run('ffprobe', [
          '-v', 'error', '-select_streams', 'v:0',
          '-show_entries', 'stream=width,height,r_frame_rate:format=duration',
          '-of', 'default=nw=1', out,
        ]);
        final info = probe.stdout.toString();
        expect(info, contains('width=1920'));
        expect(info, contains('height=1080'));
        final duration = double.parse(
            RegExp(r'duration=([\d.]+)').firstMatch(info)!.group(1)!);
        expect(duration, closeTo(6, 0.15));
      }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));
    }

    test('Compilation par lots : 20 extraits réunis', () async {
      final dir = Directory.systemTemp.createTempSync("lots d'essai");
      final out = Platform.environment['EXPORT_OUT'] != null
          ? '${Platform.environment['EXPORT_OUT']}/lots.mp4'
          : '${dir.path}/out.mp4';
      final files = <String>[];
      for (final (i, parts) in batchParts([
        for (var i = 0; i < 20; i++)
          TimeRange(_ms(i * 700 + 130), _ms(i * 700 + 130 + 2310)),
      ]).indexed) {
        final target = '${dir.path}/$i.mov';
        final run = await Process.run('ffmpeg', [
          '-hide_banner',
          ...buildExportCommand(
            input: sample!,
            output: target,
            parts: parts,
            frame: FrameMode.fit,
            encoder: VideoEncoder.x264,
            width: 1920,
            height: 1080,
            intermediate: true,
          ),
        ]);
        expect(run.exitCode, 0, reason: run.stderr.toString());
        files.add(target);
      }
      final list = File('${dir.path}/list.txt')
        ..writeAsStringSync(joinList(files));
      final run = await Process.run('ffmpeg',
          ['-hide_banner', ...buildJoinCommand(listFile: list.path, output: out)]);
      expect(run.exitCode, 0, reason: run.stderr.toString());
      final probe = await Process.run('ffprobe', [
        '-v', 'error', '-show_entries', 'stream=duration', '-of', 'csv=p=0', out,
      ]);
      final durations =
          probe.stdout.toString().trim().split('\n').map(double.parse).toList();
      expect(durations, hasLength(2));
      for (final d in durations) {
        expect(d, closeTo(20 * 2.31, 0.4));
      }
    }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

    test('Compilation : 3 passages mis bout à bout, avec sous-titres', () async {
      final dir = Directory.systemTemp.createTempSync('compil');
      final out = Platform.environment['EXPORT_OUT'] != null
          ? '${Platform.environment['EXPORT_OUT']}/compilation.mp4'
          : '${dir.path}/out.mp4';
      final parts = [
        TimeRange(_ms(14000), _ms(17000)),
        TimeRange(_ms(1000), _ms(4000)),
        TimeRange(_ms(7000), _ms(9500)),
      ];
      final ass = File('${dir.path}/subs.ass')
        ..writeAsStringSync(const SubtitleBuilder().buildForParts(
          transcript: const [
            TranscriptSegment(start: Duration(milliseconds: 14200), end: Duration(milliseconds: 16800), text: 'Premier extrait, regarde ça !'),
            TranscriptSegment(start: Duration(milliseconds: 1200), end: Duration(milliseconds: 3800), text: 'Deuxième extrait ici.'),
          ],
          parts: [for (final p in parts) (start: p.start, end: p.end)],
        ));
      final args = buildExportCommand(
        input: sample!,
        output: out,
        parts: parts,
        frame: FrameMode.crop,
        encoder: VideoEncoder.x264,
        subtitlesFile: ass.path,
        fontsDir: '${Directory.current.path}/assets/fonts',
      );
      final run = await Process.run('ffmpeg', ['-hide_banner', ...args]);
      expect(run.exitCode, 0, reason: run.stderr.toString());
      final probe = await Process.run('ffprobe', [
        '-v', 'error', '-show_entries', 'format=duration:stream=codec_type',
        '-of', 'default=nw=1', out,
      ]);
      final info = probe.stdout.toString();
      expect(info, contains('codec_type=audio'));
      final duration = double.parse(
          RegExp(r'duration=([\d.]+)').firstMatch(info)!.group(1)!);
      expect(duration, closeTo(8.5, 0.2));
    }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));
  });
}