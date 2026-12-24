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
    final work = Directory('${temp.path}/ai_clip_this_export')..createSync(recursive: true);

    // Police des sous-titres copiée sur le disque pour FFmpeg.
    final fonts = Directory('${work.path}/fonts')..createSync(recursive: true);
    final font = File('${fonts.path}/Montserrat-ExtraBold.ttf');
    if (!font.existsSync()) font.writeAsBytesSync(await loadSubtitleFont());

    // Vidéo source : le fichier lui-même, sinon une copie temporaire.
    var input = request.project.path;
    if (input == null) {
      final copy = File('${work.path}/source');
      copy.writeAsBytesSync(request.project.bytes!);
      input = copy.path;
    }

    final outDir = await _exportsDir();
    // Les exports précédents ont été enregistrés ailleurs ou abandonnés.
    for (final old in outDir.listSync()) {
      try {
        old.deleteSync(recursive: true);
      } catch (_) {}
    }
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
      lastError = await _encode(
        request: request,
        input: input,
        output: output,
        encoder: encoder,
        work: work,
        fontsDir: fonts.path,
        onProgress: onProgress,
      );
      if (lastError == null) {
        return ExportedClip(fileName: request.fileName, path: output);
      }
    }
    if (_cancelled) throw const ExportCancelled();
    throw Exception('L’export a échoué.\n$lastError');
  }

  /// Dossier privé des vidéos exportées, avant enregistrement ou partage.
  static Future<Directory> _exportsDir() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/exports')..createSync(recursive: true);
  }

  /// Exporte avec [encoder]. Une grosse compilation est faite par lots,
  /// puis réunie : la mémoire utilisée ne dépend plus du nombre d'extraits.
  Future<String?> _encode({
    required ExportRequest request,
    required String input,
    required String output,
    required VideoEncoder encoder,
    required Directory work,
    required String fontsDir,
    void Function(double progress)? onProgress,
  }) async {
    final batches = batchParts(request.parts);
    final split = batches.length > 1;
    final pieces = Directory('${work.path}/pieces');
    if (pieces.existsSync()) pieces.deleteSync(recursive: true);
    pieces.createSync(recursive: true);

    try {
      final files = <String>[];
      var done = Duration.zero;
      // La réunion finale est rapide : 3 % de la barre.
      final share = split ? 0.97 : 1.0;
      for (final (i, parts) in batches.indexed) {
        if (_cancelled) return 'arrêté';
        final ass = request.buildSubtitles(only: parts);
        final assFile = ass == null ? null : File('${work.path}/subs.ass');
        assFile?.writeAsStringSync(ass!);

        final target = split ? '${pieces.path}/$i.mov' : output;
        final length = parts.fold(Duration.zero, (s, p) => s + p.length);
        final before = done;
        final error = await _run(
          buildExportCommand(
            input: input,
            output: target,
            parts: parts,
            hasAudio: request.hasAudio,
            frame: request.frame,
            width: request.format.width,
            height: request.format.height,
            encoder: encoder,
            subtitlesFile: assFile?.path,
            fontsDir: fontsDir,
            intermediate: split,
          ),
          length,
          (p) => onProgress?.call(share *
              (before + length * p).inMilliseconds /
              request.length.inMilliseconds),
        );
        if (error != null) return error;
        files.add(target);
        done += length;
      }
      if (!split) return null;
      if (_cancelled) return 'arrêté';

      final list = File('${pieces.path}/list.txt')
        ..writeAsStringSync(joinList(files));
      return await _run(
        buildJoinCommand(
          listFile: list.path,
          output: output,
          hasAudio: request.hasAudio,
        ),
        request.length,
        (p) => onProgress?.call(share + (1 - share) * p),
      );
    } finally {
      try {
        pieces.deleteSync(recursive: true);
      } catch (_) {}
    }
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

/// Supprime les vidéos exportées restées dans l'app après une fermeture
/// (elles ne sont plus accessibles) et les morceaux d'un export interrompu.
/// Les vidéos enregistrées dans la galerie ou dans Vidéos ne sont pas
/// touchées.
Future<void> cleanupExports() async {
  Future<void> drop(String path) async {
    try {
      final dir = Directory(path);
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  try {
    final support = await getApplicationSupportDirectory();
    await drop('${support.path}/exports');
    final temp = await getTemporaryDirectory();
    await drop('${temp.path}/ai_clip_this_export');
    if (Platform.isAndroid || Platform.isIOS) {
      // Ancien emplacement (avant la version 0.19), privé sur mobile. Sous
      // Windows c'est un dossier de l'utilisateur : on n'y touche pas.
      final docs = await getApplicationDocumentsDirectory();
      await drop('${docs.path}/exports');
      await drop('${temp.path}/export');
    }
  } catch (_) {}
}
