import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../export_command.dart';
import 'clip_exporter.dart';

ClipExporter createExporter() => NativeClipExporter();

/// Export sur Android et iOS avec FFmpegKit (version LGPL « full »).
class NativeClipExporter implements ClipExporter {
  int? _sessionId;
  bool _cancelled = false;

  @override
  String get saveLabel => Platform.isWindows
      ? 'Enregistrer dans Vidéos'
      : 'Enregistrer dans la galerie';

  @override
  Future<ExportedClip> export(
    ExportRequest request, {
    void Function(double progress)? onProgress,
  }) async {
    _cancelled = false;
    final temp = await getTemporaryDirectory();
    final work = Directory('${temp.path}/export')..createSync(recursive: true);

    // Police des sous-titres copiée sur le disque pour FFmpeg.
    final fonts = Directory('${work.path}/fonts')..createSync(recursive: true);
    final font = File('${fonts.path}/Montserrat-ExtraBold.ttf');
    if (!font.existsSync()) font.writeAsBytesSync(await loadSubtitleFont());

    final ass = request.buildSubtitles();
    final assFile = ass == null ? null : File('${work.path}/subs.ass');
    assFile?.writeAsStringSync(ass!);

    // Vidéo source : le fichier lui-même, sinon une copie temporaire.
    var input = request.project.path;
    if (input == null) {
      final copy = File('${work.path}/source');
      copy.writeAsBytesSync(request.project.bytes!);
      input = copy.path;
    }

    final docs = await getApplicationDocumentsDirectory();
    final outDir = Directory('${docs.path}/exports')
      ..createSync(recursive: true);
    final output = '${outDir.path}/${request.fileName}';

    // Encodeur matériel d'abord (rapide, même qualité à 12 Mbit/s) ;
    // logiciel si la puce de l'appareil le refuse.
    final encoders = Platform.isIOS || Platform.isMacOS
        ? [VideoEncoder.appleHardware, VideoEncoder.openH264]
        : Platform.isAndroid
            ? [VideoEncoder.androidHardware, VideoEncoder.openH264]
            : Platform.isWindows
                ? [VideoEncoder.windowsHardware, VideoEncoder.openH264]
                : [VideoEncoder.openH264];

    String? lastError;
    for (final encoder in encoders) {
      if (_cancelled) break;
      final args = buildExportCommand(
        input: input,
        output: output,
        parts: request.parts,
        hasAudio: request.hasAudio,
        frame: request.frame,
        width: request.format.width,
        height: request.format.height,
        encoder: encoder,
        subtitlesFile: assFile?.path,
        fontsDir: fonts.path,
      );
      lastError = await _run(args, request.length, onProgress);
      if (lastError == null) {
        return ExportedClip(fileName: request.fileName, path: output);
      }
    }
    if (_cancelled) throw const ExportCancelled();
    throw Exception('L’export a échoué.\n$lastError');
  }

  /// Lance FFmpeg ; `null` si tout s'est bien passé, sinon la fin du journal.
  Future<String?> _run(
    List<String> args,
    Duration length,
    void Function(double progress)? onProgress,
  ) async {
    final done = Completer<String?>();
    final session = await FFmpegKit.executeWithArgumentsAsync(
      args,
      (session) async {
        final code = await session.getReturnCode();
        if (ReturnCode.isSuccess(code)) {
          done.complete(null);
        } else {
          final logs = await session.getAllLogsAsString() ?? '';
          final tail = logs.length > 1500 ? logs.substring(logs.length - 1500) : logs;
          done.complete(tail.isEmpty ? 'code $code' : tail);
        }
      },
      null,
      (statistics) {
        final total = length.inMilliseconds;
        if (total > 0) {
          onProgress?.call((statistics.getTime() / total).clamp(0.0, 1.0));
        }
      },
    );
    _sessionId = session.getSessionId();
    return done.future;
  }

  @override
  Future<void> cancel() async {
    _cancelled = true;
    await FFmpegKit.cancel(_sessionId);
  }

  @override
  Future<void> save(ExportedClip clip) async {
    if (Platform.isWindows) {
      // Dossier Vidéos\AI Clip This, puis ouverture de l'Explorateur sur
      // le fichier.
      final home = Platform.environment['USERPROFILE'] ?? '';
      final dir = Directory('$home\\Videos\\AI Clip This')
        ..createSync(recursive: true);
      final target = '${dir.path}\\${clip.fileName}';
      await File(clip.path!).copy(target);
      await Process.start('explorer.exe', ['/select,$target']);
      return;
    }
    // Gal demande l'autorisation lui-même si l'appareil en a besoin.
    await Gal.putVideo(clip.path!, album: 'AI Clip This');
  }

  @override
  Future<bool> share(ExportedClip clip) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(clip.path!, mimeType: 'video/mp4')]),
    );
    return true;
  }
}
