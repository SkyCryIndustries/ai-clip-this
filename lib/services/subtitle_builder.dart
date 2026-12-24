import '../models/audio_analysis.dart';

/// Fabrique le fichier de sous-titres (format ASS) d'un clip, au style
/// TikTok : gros texte blanc bien contouré, quelques mots à la fois,
/// le mot prononcé surligné en jaune.
class SubtitleBuilder {
  const SubtitleBuilder({
    this.maxWordsPerLine = 3,
    this.maxCharsPerLine = 18,
    this.bottomMargin = 0.27,
  });

  /// Vidéo horizontale : lignes plus longues, placées tout en bas pour ne
  /// pas couvrir l'action.
  const SubtitleBuilder.landscape()
      : maxWordsPerLine = 7,
        maxCharsPerLine = 38,
        bottomMargin = 0.07;

  /// Police embarquée dans l'app (assets/fonts, licence OFL).
  static const fontFamily = 'Montserrat ExtraBold';

  final int maxWordsPerLine;
  final int maxCharsPerLine;

  /// Distance du bas de l'image, en part de la hauteur.
  final double bottomMargin;

  /// [clipStart]/[clipEnd] : extrait exporté. Les temps du fichier partent
  /// de 0 au début du clip.
  String build({
    required List<TranscriptSegment> transcript,
    required Duration clipStart,
    required Duration clipEnd,
    int width = 1080,
    int height = 1920,
  }) {
    final buffer = StringBuffer()
      ..writeln('[Script Info]')
      ..writeln('ScriptType: v4.00+')
      ..writeln('PlayResX: $width')
      ..writeln('PlayResY: $height')
      ..writeln('WrapStyle: 2')
      ..writeln('ScaledBorderAndShadow: yes')
      ..writeln()
      ..writeln('[V4+ Styles]')
      ..writeln('Format: Name, Fontname, Fontsize, PrimaryColour, '
          'SecondaryColour, OutlineColour, BackColour, Bold, Italic, '
          'Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, '
          'BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, '
          'MarginV, Encoding')
      // Blanc, contour noir épais, légère ombre, centré, vers le bas.
      ..writeln('Style: Clip,$fontFamily,${(height * 0.05).round()},'
          '&H00FFFFFF,&H00FFFFFF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,'
          '1,${(height * 0.0045).round()},${(height * 0.0015).round()},2,'
          '${(width * 0.08).round()},${(width * 0.08).round()},'
          '${(height * bottomMargin).round()},1')
      ..writeln()
      ..writeln('[Events]')
      ..writeln('Format: Layer, Start, End, Style, Name, MarginL, MarginR, '
          'MarginV, Effect, Text');

    for (final line in lines(
      transcript: transcript,
      clipStart: clipStart,
      clipEnd: clipEnd,
    )) {
      // Une entrée par mot prononcé : la ligne reste affichée, seul le mot
      // en cours change de couleur.
      for (var active = 0; active < line.length; active++) {
        final from = line[active].start;
        final to = active + 1 < line.length
            ? line[active + 1].start
            : line[active].end;
        if (to <= from) continue;
        final text = [
          for (var k = 0; k < line.length; k++)
            k == active
                ? '{\\c&H00F7FF&}${_escape(line[k].text)}{\\c&HFFFFFF&}'
                : _escape(line[k].text),
        ].join(' ');
        buffer.writeln(
            'Dialogue: 0,${_time(from)},${_time(to)},Clip,,0,0,0,,$text');
      }
    }
    return buffer.toString();
  }

  /// Sous-titres d'une compilation : les mots de chaque passage sont
  /// recalés sur le temps de la vidéo assemblée.
  String buildForParts({
    required List<TranscriptSegment> transcript,
    required List<({Duration start, Duration end})> parts,
    int width = 1080,
    int height = 1920,
  }) {
    final shifted = <TranscriptSegment>[];
    var offset = Duration.zero;
    for (final p in parts) {
      for (final seg in transcript) {
        if (seg.end <= p.start || seg.start >= p.end) continue;
        final words = seg.words.isNotEmpty ? seg.words : _spread(seg);
        final inside = [
          for (final w in words)
            if (w.start >= p.start && w.end <= p.end)
              TranscriptWord(
                start: w.start - p.start + offset,
                end: w.end - p.start + offset,
                text: w.text,
              ),
        ];
        if (inside.isEmpty) continue;
        shifted.add(TranscriptSegment(
          start: inside.first.start,
          end: inside.last.end,
          text: inside.map((w) => w.text).join(' '),
          words: inside,
        ));
      }
      offset += p.end - p.start;
    }
    return build(
      transcript: shifted,
      clipStart: Duration.zero,
      clipEnd: offset,
      width: width,
      height: height,
    );
  }

  /// Regroupe les mots du clip en lignes courtes (temps relatifs au clip).
  List<List<TranscriptWord>> lines({
    required List<TranscriptSegment> transcript,
    required Duration clipStart,
    required Duration clipEnd,
  }) {
    final result = <List<TranscriptWord>>[];
    for (final segment in transcript) {
      if (segment.end <= clipStart || segment.start >= clipEnd) continue;
      final words = segment.words.isNotEmpty
          ? segment.words
          : _spread(segment);

      var current = <TranscriptWord>[];
      var chars = 0;
      for (final w in words) {
        if (w.end <= clipStart || w.start >= clipEnd) continue;
        final relative = TranscriptWord(
          start: _max(w.start - clipStart, Duration.zero),
          end: _min(w.end, clipEnd) - clipStart,
          text: w.text,
        );
        final wouldBe = chars + (current.isEmpty ? 0 : 1) + w.text.length;
        if (current.isNotEmpty &&
            (current.length >= maxWordsPerLine || wouldBe > maxCharsPerLine)) {
          result.add(current);
          current = [];
          chars = 0;
        }
        chars += (current.isEmpty ? 0 : 1) + w.text.length;
        current.add(relative);
        // Une ponctuation forte termine la ligne.
        if (RegExp(r'[.!?…]$').hasMatch(w.text)) {
          result.add(current);
          current = [];
          chars = 0;
        }
      }
      if (current.isNotEmpty) result.add(current);
    }
    return result;
  }

  /// Phrase sans horodatage par mot : temps réparti selon la longueur.
  static List<TranscriptWord> _spread(TranscriptSegment s) {
    final words = s.text.trim().split(RegExp(r'\s+'));
    final total = words.fold<int>(0, (n, w) => n + w.length + 1);
    final span = (s.end - s.start).inMicroseconds;
    var cursor = 0;
    return [
      for (final w in words)
        TranscriptWord(
          start: s.start + Duration(microseconds: span * cursor ~/ total),
          end: s.start +
              Duration(microseconds: span * (cursor += w.length + 1) ~/ total),
          text: w,
        ),
    ];
  }

  static String _escape(String text) => text
      .replaceAll('\\', '\\\\')
      .replaceAll('{', '(')
      .replaceAll('}', ')')
      .replaceAll('\n', ' ');

  /// Format ASS : h:mm:ss.cc
  static String _time(Duration d) {
    final cs = (d.inMilliseconds / 10).round();
    final h = cs ~/ 360000;
    final m = (cs ~/ 6000) % 60;
    final s = (cs ~/ 100) % 60;
    final c = cs % 100;
    String two(int v) => v.toString().padLeft(2, '0');
    return '$h:${two(m)}:${two(s)}.${two(c)}';
  }

  static Duration _max(Duration a, Duration b) => a > b ? a : b;
  static Duration _min(Duration a, Duration b) => a < b ? a : b;
}
