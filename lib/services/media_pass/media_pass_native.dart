import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:path_provider/path_provider.dart';

import '../quick_analysis_service.dart' show QuickAnalysisService;
import '../video_signals.dart';
import 'media_pass.dart';

Directory? _lastDir;

Future<MediaPassResult?> runMediaPass({
  required String path,
  required Duration videoDuration,
  void Function(Duration done)? onProgress,
}) async {
  try {
    await cleanupMediaPass();
    final temp = await getTemporaryDirectory();
    final dir = Directory(
        '${temp.path}/analyse_${DateTime.now().microsecondsSinceEpoch}')
      ..createSync(recursive: true);
    _lastDir = dir;
    final motionFile = '${dir.path}/motion.gray';
    final cutsFile = '${dir.path}/cuts.txt';
    final audioFile = '${dir.path}/audio.s16';

    final probe = await _probe(path);
    final hardware = Platform.isAndroid ? _androidDecoder(probe.codec) : null;
    final attempts = <List<String>>[
      if (hardware != null) ['-c:v', hardware],
      ['-threads', '0'],
    ];

    for (final decoder in attempts) {
      final args = [
        ...buildSignalsCommand(
          input: path,
          motionFile: motionFile,
          cutsFile: cutsFile,
          decoder: decoder,
        ),
        // Le son, dans la même lecture : 16 kHz mono, 16 bits.
        if (probe.hasAudio) ...[
          '-map', '0:a:0', '-vn', '-ac', '1', '-ar', '16000',
          '-f', 's16le', audioFile,
        ],
      ];
      final ok = await _run(args, onProgress);
      if (!ok || !File(motionFile).existsSync()) continue;

      final frames = await File(motionFile).readAsBytes();
      const frame = 64 * 64;
      final raw = <double>[0];
      for (var i = frame; i + frame <= frames.length; i += frame) {
        raw.add(_difference(frames, i - frame, i, frame));
      }
      final cutsText = File(cutsFile).existsSync()
          ? await File(cutsFile).readAsString()
          : '';

      return MediaPassResult(
        hasAudio: probe.hasAudio && File(audioFile).existsSync(),
        audio: () => _readPcm(audioFile),
        signals: VideoSignals(
          motion: QuickAnalysisService.normalizeMotion(raw),
          cuts: parseCuts(cutsText),
          preciseCuts: true,
        ),
      );
    }
    return null;
  } catch (_) {
    return null;
  }
}

Future<void> cleanupMediaPass() async {
  final dir = _lastDir;
  _lastDir = null;
  if (dir != null && dir.existsSync()) {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }
}

/// Lit le son 16 bits par morceaux de 30 s et le convertit pour Whisper.
Stream<Float32List> _readPcm(String file) async* {
  if (!File(file).existsSync()) return;
  final raf = await File(file).open();
  try {
    const chunkBytes = 16000 * 2 * 30;
    while (true) {
      final bytes = await raf.read(chunkBytes);
      if (bytes.isEmpty) break;
      final even = bytes.length - bytes.length % 2;
      final view = ByteData.sublistView(bytes, 0, even);
      final out = Float32List(even ~/ 2);
      for (var i = 0; i < out.length; i++) {
        out[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
      }
      yield out;
    }
  } finally {
    await raf.close();
  }
}

double _difference(Uint8List data, int a, int b, int length) {
  var sum = 0;
  for (var i = 0; i < length; i++) {
    sum += (data[a + i] - data[b + i]).abs();
  }
  return sum / length / 255;
}

class _Probe {
  const _Probe(this.codec, this.hasAudio);
  final String? codec;
  final bool hasAudio;
}

Future<_Probe> _probe(String path) async {
  final info =
      (await FFprobeKit.getMediaInformation(path)).getMediaInformation();
  final streams = info?.getStreams() ?? const [];
  final video = streams.where((s) => s.getType() == 'video');
  return _Probe(
    video.isEmpty ? null : video.first.getCodec(),
    streams.any((s) => s.getType() == 'audio'),
  );
}

String? _androidDecoder(String? codec) => switch (codec) {
      'h264' => 'h264_mediacodec',
      'hevc' => 'hevc_mediacodec',
      'vp9' => 'vp9_mediacodec',
      'vp8' => 'vp8_mediacodec',
      'av1' => 'av1_mediacodec',
      _ => null,
    };

Future<bool> _run(List<String> args, void Function(Duration)? onProgress) async {
  final done = Completer<bool>();
  await FFmpegKit.executeWithArgumentsAsync(
    args,
    (session) async =>
        done.complete(ReturnCode.isSuccess(await session.getReturnCode())),
    null,
    (statistics) =>
        onProgress?.call(Duration(milliseconds: statistics.getTime().round())),
  );
  return done.future;
}
