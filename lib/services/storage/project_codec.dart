import '../../models/analysis_mode.dart';
import '../../models/audio_analysis.dart';
import '../../models/clip_length.dart';
import '../../models/compilation.dart';
import '../../models/edit_style.dart';
import '../../models/video_analysis.dart';
import '../../models/video_format.dart';
import '../../models/video_project.dart';
import '../sound/audio_events.dart';
import '../video_signals.dart';

/// Version du format de sauvegarde. À augmenter si le format change, pour
/// pouvoir relire les anciens projets.
const projectFormatVersion = 1;

/// Projet → JSON (tout sauf le contenu de la vidéo elle-même).
Map<String, dynamic> encodeProject(VideoProject p) => {
      'format': projectFormatVersion,
      'id': p.id,
      'name': p.name,
      'importedAt': p.importedAt.toIso8601String(),
      'path': p.path,
      'duration': p.duration?.inMilliseconds,
      'analysisMode': p.analysisMode.name,
      'analyzedWith': p.analyzedWith?.name,
      'clipLength': p.clipLength.name,
      'lengthFormat': p.lengthFormat.name,
      'editStyle': p.editStyle.name,
      'videoFormat': p.videoFormat.name,
      'loudnessWindowMs': p.loudnessWindow.inMilliseconds,
      'loudness': p.loudness == null ? null : _round(p.loudness!),
      'signals': p.signals == null
          ? null
          : {
              'motion': _round(p.signals!.motion),
              'cuts': [for (final c in p.signals!.cuts) c.inMilliseconds],
              'precise': p.signals!.preciseCuts,
            },
      'events': p.events == null
          ? null
          : {
              'windowMs': p.events!.window.inMilliseconds,
              'laughter': _round(p.events!.laughter),
              'applause': _round(p.events!.applause),
              'scream': _round(p.events!.scream),
              'impact': _round(p.events!.impact),
              'speech': _round(p.events!.speech),
            },
      'transcript': p.transcript == null
          ? null
          : [
              for (final s in p.transcript!)
                {
                  's': s.start.inMilliseconds,
                  'e': s.end.inMilliseconds,
                  't': s.text,
                  if (s.words.isNotEmpty)
                    'w': [
                      for (final w in s.words)
                        [w.start.inMilliseconds, w.end.inMilliseconds, w.text],
                    ],
                },
            ],
      'clips': p.clips == null
          ? null
          : [
              for (final c in p.clips!)
                {
                  's': c.start.inMilliseconds,
                  'e': c.end.inMilliseconds,
                  'score': c.score,
                  'title': c.title,
                  'why': c.explanation,
                },
            ],
      'compilation': p.compilation == null
          ? null
          : [for (final r in p.compilation!.parts) _part(r)],
      'alternates': p.compilation == null
          ? null
          : [for (final r in p.compilation!.alternates) _part(r)],
    };

/// JSON → projet. `null` si le fichier est illisible.
VideoProject? decodeProject(Map<String, dynamic> j) {
  try {
    Duration ms(Object? v) => Duration(milliseconds: (v as num).toInt());
    T byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.firstWhere((v) => v.name == name, orElse: () => fallback);
    List<double> doubles(Object? v) =>
        [for (final x in (v as List)) (x as num).toDouble()];

    final p = VideoProject(
      id: j['id'] as String,
      name: j['name'] as String,
      importedAt: DateTime.parse(j['importedAt'] as String),
      path: j['path'] as String?,
      duration: j['duration'] == null ? null : ms(j['duration']),
    )
      ..analysisMode =
          byName(AnalysisMode.values, j['analysisMode'], AnalysisMode.quick)
      ..analyzedWith = j['analyzedWith'] == null
          ? null
          : byName(AnalysisMode.values, j['analyzedWith'], AnalysisMode.quick)
      ..clipLength =
          byName(ClipLength.values, j['clipLength'], ClipLength.short)
      ..lengthFormat =
          byName(LengthFormat.values, j['lengthFormat'], LengthFormat.short)
      ..editStyle =
          byName(EditStyle.values, j['editStyle'], EditStyle.sequence)
      ..videoFormat =
          byName(VideoFormat.values, j['videoFormat'], VideoFormat.vertical)
      ..loudnessWindow = ms(j['loudnessWindowMs'] ?? 500)
      ..loudness = j['loudness'] == null ? null : doubles(j['loudness']);

    final signals = j['signals'] as Map<String, dynamic>?;
    if (signals != null) {
      p.signals = VideoSignals(
        motion: doubles(signals['motion']),
        cuts: [for (final c in signals['cuts'] as List) ms(c)],
        preciseCuts: signals['precise'] as bool? ?? false,
      );
    }

    final events = j['events'] as Map<String, dynamic>?;
    if (events != null) {
      p.events = AudioEvents(
        window: ms(events['windowMs']),
        laughter: doubles(events['laughter']),
        applause: doubles(events['applause']),
        scream: doubles(events['scream']),
        impact: doubles(events['impact']),
        speech: doubles(events['speech']),
      );
    }

    final transcript = j['transcript'] as List?;
    if (transcript != null) {
      p.transcript = [
        for (final s in transcript.cast<Map<String, dynamic>>())
          TranscriptSegment(
            start: ms(s['s']),
            end: ms(s['e']),
            text: s['t'] as String,
            words: [
              for (final w in (s['w'] as List? ?? const []).cast<List>())
                TranscriptWord(
                  start: ms(w[0]),
                  end: ms(w[1]),
                  text: w[2] as String,
                ),
            ],
          ),
      ];
    }

    final clips = j['clips'] as List?;
    if (clips != null) {
      p.clips = [
        for (final c in clips.cast<Map<String, dynamic>>())
          ClipCandidate(
            start: ms(c['s']),
            end: ms(c['e']),
            score: (c['score'] as num).toDouble(),
            title: c['title'] as String,
            explanation: c['why'] as String,
          ),
      ];
    }

    ReelPart part(Map<String, dynamic> r) => ReelPart(
          start: ms(r['s']),
          end: ms(r['e']),
          score: (r['score'] as num).toDouble(),
          reason: r['why'] as String,
          included: r['on'] as bool? ?? true,
        );
    final compilation = j['compilation'] as List?;
    if (compilation != null) {
      p.compilation = CompilationPlan(
        [for (final r in compilation.cast<Map<String, dynamic>>()) part(r)],
        alternates: [
          for (final r in (j['alternates'] as List? ?? const [])
              .cast<Map<String, dynamic>>())
            part(r),
        ],
      );
    }
    return p;
  } catch (_) {
    return null;
  }
}

Map<String, dynamic> _part(ReelPart r) => {
      's': r.start.inMilliseconds,
      'e': r.end.inMilliseconds,
      'score': r.score,
      'why': r.reason,
      'on': r.included,
    };

/// 3 décimales suffisent (valeurs entre 0 et 1) et divisent la taille du
/// fichier par trois.
List<double> _round(List<double> v) =>
    [for (final x in v) (x * 1000).roundToDouble() / 1000];
