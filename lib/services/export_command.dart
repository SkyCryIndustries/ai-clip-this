/// Comment remplir l'image exportée (verticale ou horizontale).
enum FrameMode {
  /// L'image entière, centrée, sur un fond flou fait de la vidéo elle-même.
  /// Rien n'est coupé : le plus sûr pour ne pas rater l'action.
  blurredBackground('Fond flou', 'Toute l’image, sur un fond flou'),

  /// La vidéo remplit tout l'écran ; les côtés sont coupés.
  crop('Plein écran', 'Remplit l’écran, coupe ce qui dépasse'),

  /// L'image entière, sans fond flou à calculer. Utilisé tout seul quand la
  /// source a déjà la forme du format choisi (bien plus rapide).
  fit('Image entière', 'La vidéo a déjà le bon format');

  /// Cadrages proposés à l'utilisateur.
  static const choices = [blurredBackground, crop];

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

/// Un passage de la vidéo source.
class TimeRange {
  const TimeRange(this.start, this.end);

  final Duration start;
  final Duration end;

  Duration get length => end - start;
}

/// Construit la commande FFmpeg qui transforme un ou plusieurs passages en
/// une vidéo de [width]×[height] : verticale (TikTok) ou horizontale
/// (YouTube).
///
/// Plusieurs passages (compilation) sont mis bout à bout. Chaque passage
/// est lu directement à sa position (pas de décodage de toute la vidéo).
/// Même commande sur Android, iOS, Windows et dans le navigateur : seuls
/// les chemins et l'encodeur changent.
List<String> buildExportCommand({
  required String input,
  required String output,
  required List<TimeRange> parts,
  required FrameMode frame,
  required VideoEncoder encoder,
  bool hasAudio = true,
  String? subtitlesFile,
  String? fontsDir,
  int width = 1080,
  int height = 1920,
}) {
  assert(parts.isNotEmpty);
  final w = width, h = height;

  final inputs = <String>[
    for (final p in parts) ...[
      '-ss', _seconds(p.start),
      '-t', _seconds(p.length),
      '-i', input,
    ],
  ];

  // Source vidéo (et son) : un seul passage, ou les passages enchaînés.
  final String join;
  final String videoIn;
  String? audioOut;
  if (parts.length == 1) {
    join = '';
    videoIn = '[0:v]';
  } else {
    final n = parts.length;
    final pieces = StringBuffer();
    for (var i = 0; i < n; i++) {
      pieces.write('[$i:v]setpts=PTS-STARTPTS[v$i];');
      if (hasAudio) pieces.write('[$i:a]asetpts=PTS-STARTPTS[a$i];');
    }
    final labels = [
      for (var i = 0; i < n; i++) hasAudio ? '[v$i][a$i]' : '[v$i]',
    ].join();
    join = '$pieces${labels}concat=n=$n:v=1:a=${hasAudio ? 1 : 0}'
        '[cv]${hasAudio ? '[ca]' : ''};';
    videoIn = '[cv]';
    if (hasAudio) audioOut = '[ca]';
  }

  // Le fond est flouté en petit puis agrandi : même rendu, bien plus rapide.
  final String video = switch (frame) {
    FrameMode.crop => '${videoIn}scale=$w:$h:force_original_aspect_ratio=increase,'
        'crop=$w:$h,setsar=1[base]',
    FrameMode.fit => '${videoIn}scale=$w:$h:force_original_aspect_ratio=decrease,'
        'pad=$w:$h:(ow-iw)/2:(oh-ih)/2,setsar=1[base]',
    FrameMode.blurredBackground => '${videoIn}split=2[bgsrc][fgsrc];'
        '[bgsrc]scale=${w ~/ 4}:${h ~/ 4}:force_original_aspect_ratio=increase,'
        'crop=${w ~/ 4}:${h ~/ 4},gblur=sigma=12,eq=brightness=-0.06,'
        'scale=$w:$h[bg];'
        '[fgsrc]scale=$w:$h:force_original_aspect_ratio=decrease[fg];'
        '[bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1[base]',
  };

  final String finish;
  if (subtitlesFile != null) {
    final fonts = fontsDir == null ? '' : ':fontsdir=${_quote(fontsDir)}';
    finish = '[base]ass=${_quote(subtitlesFile)}$fonts,format=yuv420p[out]';
  } else {
    finish = '[base]format=yuv420p[out]';
  }

  return [
    '-y',
    ...inputs,
    '-filter_complex', '$join$video;$finish',
    '-map', '[out]',
    if (audioOut != null) ...['-map', audioOut] else if (hasAudio) ...['-map', '0:a?'],
    ...encoder.args,
    if (hasAudio) ...['-c:a', 'aac', '-b:a', '192k', '-ar', '48000'],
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
