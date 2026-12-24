import 'dart:js_interop';

import '../export_command.dart';
import 'clip_exporter.dart';

ClipExporter createExporter() => WebClipExporter();

@JS('aiClipThis')
external _Bridge? get _bridge;

extension type _Bridge(JSObject _) implements JSObject {
  external JSPromise<JSUint8Array> exportClip(_ExportOptions options);
  external void cancelExport();
  external JSBoolean downloadFile(JSUint8Array bytes, JSString name);
  external JSPromise<JSBoolean> shareFile(JSUint8Array bytes, JSString name);
}

extension type _ExportOptions._(JSObject _) implements JSObject {
  external factory _ExportOptions({
    JSUint8Array input,
    JSArray<JSString> args,
    JSString? ass,
    JSUint8Array font,
    JSFunction onProgress,
  });
}

/// Export dans le navigateur avec ffmpeg.wasm (voir web/clip_export.js).
class WebClipExporter implements ClipExporter {
  bool _cancelled = false;

  @override
  String get saveLabel => 'Télécharger';

  _Bridge get _js {
    final bridge = _bridge;
    if (bridge == null) {
      throw Exception('Le module d’export n’est pas chargé (clip_export.js).');
    }
    return bridge;
  }

  @override
  Future<ExportedClip> export(
    ExportRequest request, {
    void Function(double progress)? onProgress,
  }) async {
    _cancelled = false;
    final bytes = request.project.bytes;
    if (bytes == null) throw Exception('Vidéo introuvable.');
    final ass = request.buildSubtitles();

    final args = buildExportCommand(
      input: '/in',
      output: '/out.mp4',
      parts: request.parts,
      hasAudio: request.hasAudio,
      frame: request.frame,
      width: request.format.width,
      height: request.format.height,
      encoder: VideoEncoder.x264,
      subtitlesFile: ass == null ? null : '/subs.ass',
      fontsDir: '/fonts',
    );

    final total = request.length.inMilliseconds / 1000;
    try {
      final result = await _js
          .exportClip(_ExportOptions(
            input: bytes.toJS,
            args: [for (final a in args) a.toJS].toJS,
            ass: ass?.toJS,
            font: (await loadSubtitleFont()).toJS,
            onProgress: ((JSNumber seconds) {
              if (total > 0) {
                onProgress?.call(
                    (seconds.toDartDouble / total).clamp(0.0, 1.0));
              }
            }).toJS,
          ))
          .toDart;
      return ExportedClip(fileName: request.fileName, bytes: result.toDart);
    } catch (e) {
      if (_cancelled) throw const ExportCancelled();
      rethrow;
    }
  }

  @override
  Future<void> cancel() async {
    _cancelled = true;
    _js.cancelExport();
  }

  @override
  Future<void> save(ExportedClip clip) async {
    _js.downloadFile(clip.bytes!.toJS, clip.fileName.toJS);
  }

  @override
  Future<bool> share(ExportedClip clip) async {
    final shared =
        await _js.shareFile(clip.bytes!.toJS, clip.fileName.toJS).toDart;
    return shared.toDart;
  }
}


/// Navigateur : aucun fichier n'est gardé.
Future<void> cleanupExports() async {}
