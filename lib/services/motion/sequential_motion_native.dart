import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:path_provider/path_provider.dart';

/// Lit la vidéo d'une traite avec FFmpeg et garde une image par seconde,
/// réduite à [size]×[size] en niveaux de gris.
///
/// Beaucoup plus rapide que d'aller chercher chaque seconde séparément :
/// la vidéo n'est décodée qu'une fois, par la puce vidéo du téléphone quand
/// c'est possible. Mêmes images qu'avant.
///
/// `null` si FFmpeg n'y arrive pas (on retombera sur l'autre méthode).
Future<List<Uint8List>?> readGrayFramesSequentially({
  required String path,
  required Duration videoDuration,
  required int size,
  void Function(int done, int total)? onProgress,
}) async {
  try {
    final temp = await getTemporaryDirectory();
    final out = File('${temp.path}/motion_${DateTime.now().microsecondsSinceEpoch}.gray');
    final total = videoDuration.inSeconds;

    // Décodeur matériel selon le format de la vidéo (Android), sinon logiciel.
    final hardware = Platform.isAndroid ? await _androidDecoder(path) : null;
    final attempts = <List<String>>[
      if (hardware != null) ['-c:v', hardware],
      // Logiciel : les images non référencées sont sautées (au pire une
      // image d'écart sur 30 : invisible pour mesurer le mouvement).
      ['-skip_frame', 'nonref', '-threads', '0'],
    ];

    for (final decoder in attempts) {
      final ok = await _run([
        '-y', '-hide_banner', '-nostdin',
        ...decoder,
        '-i', path,
        '-an', '-sn', '-dn',
        '-vf', 'fps=1,scale=$size:$size:flags=area,format=gray',
        '-f', 'rawvideo',
        out.path,
      ], videoDuration, (seconds) => onProgress?.call(seconds, total));
      if (ok && out.existsSync()) {
        final bytes = await out.readAsBytes();
        await out.delete();
        final frame = size * size;
        return [
          for (var i = 0; i + frame <= bytes.length; i += frame)
            Uint8List.sublistView(bytes, i, i + frame),
        ];
      }
    }
    return null;
  } catch (_) {
    return null;
  }
}

Future<String?> _androidDecoder(String path) async {
  final info = (await FFprobeKit.getMediaInformation(path)).getMediaInformation();
  final video = info?.getStreams().where((s) => s.getType() == 'video');
  final codec = (video == null || video.isEmpty) ? null : video.first.getCodec();
  return switch (codec) {
    'h264' => 'h264_mediacodec',
    'hevc' => 'hevc_mediacodec',
    'vp9' => 'vp9_mediacodec',
    'vp8' => 'vp8_mediacodec',
    'av1' => 'av1_mediacodec',
    _ => null,
  };
}

Future<bool> _run(
  List<String> args,
  Duration duration,
  void Function(int seconds) onSeconds,
) async {
  final done = Completer<bool>();
  await FFmpegKit.executeWithArgumentsAsync(
    args,
    (session) async =>
        done.complete(ReturnCode.isSuccess(await session.getReturnCode())),
    null,
    (statistics) => onSeconds(statistics.getTime() ~/ 1000),
  );
  return done.future;
}
