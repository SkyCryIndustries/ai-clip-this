/// Comment remplir l'écran vertical 9:16.
enum FrameMode {
  /// L'image entière, centrée, sur un fond flou fait de la vidéo elle-même.
  /// Rien n'est coupé : le plus sûr pour ne pas rater l'action.
  blurredBackground('Fond flou', 'Toute l’image, sur un fond flou'),

  /// La vidéo remplit tout l'écran ; les côtés sont coupés.
  crop('Plein écran', 'Remplit l’écran, coupe les côtés');

  const FrameMode(this.label, this.description);

  final String label;
  final String description;
}

/// Encodeur vidéo à utiliser selon l'appareil.
enum VideoEncoder {
  /// Puce matérielle Android (rapide). Repli : [openH264].
  androidHardware(['-c:v', 'h264_mediacodec', '-b:v', '12M']),

  /// Logiciel, disponible partout dans FFmpegKit.
  openH264(['-c:v', 'libopenh264', '-b:v', '12M', '-allow_skip_frames', '0']),

  /// Carte graphique sous Windows (Media Foundation). Repli : [openH264].
  windowsHardware(['-c:v', 'h264_mf', '-b:v', '12M', '-rate_control', 'cbr']),

  /// Puce matérielle Apple (iPhone, iPad, Mac).
  appleHardware(['-c:v', 'h264_videotoolbox', '-b:v', '12M']),

  /// x264 : le navigateur (ffmpeg.wasm) et les tests.
  x264(['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20']);

  const VideoEncoder(this.args);

  final List<String> args;
}

/// Construit la commande FFmpeg qui transforme un extrait en vidéo
/// verticale 1080×1920 prête pour TikTok, Reels et Shorts.
///
/// Même commande sur Android, iOS et dans le navigateur : seuls les chemins
/// et l'encodeur changent.
List<String> buildExportCommand({
  required String input,
  required String output,
  required Duration start,
  required Duration end,
  required FrameMode frame,
  required VideoEncoder encoder,
  String? subtitlesFile,
  String? fontsDir,
  int width = 1080,
  int height = 1920,
}) {
  final w = width, h = height;
  // Le fond est flouté en petit puis agrandi : même rendu, bien plus rapide.
  final String video = switch (frame) {
    FrameMode.crop => '[0:v]scale=$w:$h:force_original_aspect_ratio=increase,'
        'crop=$w:$h,setsar=1[base]',
    FrameMode.blurredBackground => '[0:v]split=2[bgsrc][fgsrc];'
        '[bgsrc]scale=${w ~/ 4}:${h ~/ 4}:force_original_aspect_ratio=increase,'
        'crop=${w ~/ 4}:${h ~/ 4},gblur=sigma=12,eq=brightness=-0.06,'
        'scale=$w:$h[bg];'
        '[fgsrc]scale=$w:$h:force_original_aspect_ratio=decrease[fg];'
        '[bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1[base]',
  };

  final String graph;
  if (subtitlesFile != null) {
    final fonts = fontsDir == null ? '' : ':fontsdir=${_quote(fontsDir)}';
    graph = '$video;[base]ass=${_quote(subtitlesFile)}$fonts,'
        'format=yuv420p[out]';
  } else {
    graph = '$video;[base]format=yuv420p[out]';
  }

  final seconds = (end - start).inMilliseconds / 1000;
  return [
    '-y',
    '-ss', _seconds(start),
    '-i', input,
    '-t', seconds.toStringAsFixed(3),
    '-filter_complex', graph,
    '-map', '[out]',
    '-map', '0:a?',
    ...encoder.args,
    '-c:a', 'aac', '-b:a', '192k', '-ar', '48000',
    '-movflags', '+faststart',
    output,
  ];
}

String _seconds(Duration d) => (d.inMilliseconds / 1000).toStringAsFixed(3);

/// Les chemins dans un filtre FFmpeg : les « : » et « ' » doivent être
/// protégés (chemins Windows, noms de fichiers avec apostrophe).
String _quote(String path) => path
    .replaceAll('\\', '/')
    .replaceAll(':', r'\:')
    .replaceAll("'", r"\'");
