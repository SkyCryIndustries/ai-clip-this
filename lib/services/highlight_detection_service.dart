import 'dart:math' as math;

import '../models/audio_analysis.dart';
import '../models/clip_length.dart';
import '../models/video_analysis.dart';
import 'clip_scoring_service.dart';
import 'clip_selection_service.dart';

/// Trouve les moments forts d'une vidéo à partir de sa transcription et de
/// son volume sonore. Tout est calculé sur l'appareil, sans IA externe.
///
/// 1. On génère des extraits candidats qui commencent et finissent sur une
///    phrase (pas de coupe au milieu d'un mot), de la longueur choisie
///    (voir [ClipLength]).
/// 2. On note chacun : volume (rires, cris, applaudissements), réactions
///    dans le texte (!, ?, « incroyable »…), débit de parole, et si
///    l'extrait forme un passage complet.
/// 3. On garde les meilleurs qui ne se chevauchent pas.
class HighlightDetectionService {
  HighlightDetectionService({
    ClipScoringService? scoring,
    ClipSelectionService? selection,
  })  : _scoring = scoring ?? ClipScoringService(),
        _selection = selection ?? ClipSelectionService();

  final ClipScoringService _scoring;
  final ClipSelectionService _selection;

  static const _reactionWords = [
    // français
    'incroyable', 'wow', 'waouh', 'ouah', 'oh là', 'regarde', 'regardez',
    'attention', 'énorme', 'dingue', 'fou', 'folle', 'génial', 'jamais',
    'putain', 'mdr', 'trop bien', 'c\'est pas possible', 'quoi ?',
    'sérieux', 'oh non', 'bravo', 'secret', 'astuce', 'important',
    // anglais
    'amazing', 'insane', 'crazy', 'oh my god', 'omg', 'look at', 'watch',
    'wait', 'no way', 'unbelievable', 'awesome', 'never',
  ];

  /// Un mot entier seulement : « fou » ne doit pas compter dans « foule ».
  static final _reactionPatterns = [
    for (final w in _reactionWords)
      RegExp('(?<![\\p{L}])${RegExp.escape(w)}(?![\\p{L}])', unicode: true),
  ];

  static final _laughter = RegExp(
    r'\[(rires?|laughter|laughs?|applaudissements|applause|cris)\]|'
    r'\((rires?|laughter|laughs?|applaudissements|applause)\)|'
    r'\b(ha){2,}\b|\b(ah){3,}\b|\bmdr\b|\blol\b',
    caseSensitive: false,
  );

  /// [loudness] : volume normalisé (voir `LoudnessMeter.normalize`), une
  /// valeur par fenêtre de [loudnessWindow].
  List<ClipCandidate> detect({
    required List<TranscriptSegment> transcript,
    required List<double> loudness,
    required Duration loudnessWindow,
    required Duration videoDuration,
    ClipLength length = ClipLength.short,
    int maxClips = 5,
  }) {
    final candidates = transcript.isEmpty
        ? _candidatesFromAudioOnly(
            loudness, loudnessWindow, videoDuration, length)
        : _candidatesFromTranscript(
            transcript, loudness, loudnessWindow, length);

    return _selection.selectTopClips(candidates, limit: maxClips);
  }

  // --- Génération des candidats -------------------------------------------
  // --- Génération des candidats -------------------------------------------

  /// Les mesures de chaque phrase sont calculées une seule fois, puis
  /// additionnées : même une vidéo de 3 h s'analyse en une fraction de
  /// seconde, quelle que soit la longueur choisie.
  List<ClipCandidate> _candidatesFromTranscript(
    List<TranscriptSegment> segments,
    List<double> loudness,
    Duration window,
    ClipLength clipLength,
  ) {
    final n = segments.length;
    final reactions = List<int>.filled(n + 1, 0); // sommes cumulées
    final words = List<int>.filled(n + 1, 0);
    final peaks = List<double>.filled(n, 0);
    final endsSentence = List<bool>.filled(n, false);
    final hooks = List<bool>.filled(n, false);
    final wordPattern = RegExp(r'\S+');

    for (var k = 0; k < n; k++) {
      final text = segments[k].text;
      reactions[k + 1] = reactions[k] + _countReactions(text);
      words[k + 1] = words[k] + wordPattern.allMatches(text).length;
      peaks[k] = _peak(loudness, window, segments[k].start, segments[k].end);
      endsSentence[k] = _endsSentence(text);
      hooks[k] = text.contains('!') || text.contains('?');
    }

    final result = <ClipCandidate>[];
    final targets = clipLength.targets;

    for (var i = 0; i < n; i++) {
      final top = _Top3();
      var targetIndex = 0;
      for (var j = i; j < n && targetIndex < targets.length; j++) {
        top.add(peaks[j]);
        final length = segments[j].end - segments[i].start;
        if (length > clipLength.max) break;
        if (length < targets[targetIndex]) continue;

        final seconds = math.max(1, length.inMilliseconds / 1000);

        // Réactions dans le texte, ramenées à 10 secondes.
        final r = reactions[j + 1] - reactions[i];
        final dialogue = (r * 10 / seconds / 2).clamp(0.0, 1.0);

        // Débit : ~1 mot/s = mou, ~3,5 mots/s = très dynamique.
        final w = words[j + 1] - words[i];
        final pacing = ((w / seconds - 1) / 2.5).clamp(0.0, 1.0);

        // Passage complet : commence après une fin de phrase, finit sur une.
        final startsClean = i == 0 || endsSentence[i - 1];
        final context = (startsClean ? 0.4 : 0.0) +
            (endsSentence[j] ? 0.4 : 0.0) +
            (hooks[i] ? 0.2 : 0.0);

        final candidate = _scoring.createCandidate(
          start: segments[i].start,
          end: segments[j].end,
          title: _title(segments[i].text),
          // Pas encore d'analyse de l'image : valeur neutre.
          visualInterest: 0.5,
          audioInterest: top.average,
          dialogueInterest: dialogue,
          contextRelevance: context,
          pacing: pacing,
        );
        result.add(_withLengthPreference(candidate, seconds, clipLength));

        // Passe à la longueur visée suivante.
        while (targetIndex < targets.length &&
            length >= targets[targetIndex]) {
          targetIndex++;
        }
      }
    }
    return result;
  }

  /// Vidéo sans parole (musique, sport…) : fenêtres fixes, volume seul.
  List<ClipCandidate> _candidatesFromAudioOnly(
    List<double> loudness,
    Duration window,
    Duration videoDuration,
    ClipLength clipLength,
  ) {
    final result = <ClipCandidate>[];
    if (videoDuration < clipLength.min) return result;

    // Si la vidéo est plus courte que la longueur idéale, un seul clip.
    final size =
        videoDuration < clipLength.ideal ? videoDuration : clipLength.ideal;
    const step = Duration(seconds: 5);

    // Pic de volume de chaque bloc de 5 s, calculé une fois.
    final blockCount = (videoDuration.inMilliseconds / step.inMilliseconds).ceil();
    final blocks = [
      for (var b = 0; b < blockCount; b++)
        _peak(loudness, window, step * b, step * (b + 1)),
    ];
    final blocksPerClip = (size.inMilliseconds / step.inMilliseconds).floor();

    for (var b = 0; b + blocksPerClip <= blockCount; b++) {
      final start = step * b;
      final end = start + size;
      if (end > videoDuration) break;
      final top = _Top3();
      for (var k = b; k < b + blocksPerClip; k++) {
        top.add(blocks[k]);
      }
      result.add(_scoring.createCandidate(
        start: start,
        end: end,
        title: 'Moment fort à ${_clock(start)}',
        visualInterest: 0.5,
        audioInterest: top.average,
        dialogueInterest: 0,
        contextRelevance: 0.5,
        pacing: 0.5,
      ));
    }
    return result;
  }

  // --- Notation ------------------------------------------------------------

  /// Légère préférence pour les extraits proches de la longueur idéale.
  ClipCandidate _withLengthPreference(
    ClipCandidate c,
    num seconds,
    ClipLength clipLength,
  ) {
    final ideal = clipLength.ideal.inSeconds;
    final gap = (seconds - ideal).abs() / ideal;
    final factor = 1 - 0.15 * gap.clamp(0.0, 1.0);
    return ClipCandidate(
      start: c.start,
      end: c.end,
      score: c.score * factor,
      title: c.title,
      explanation: c.explanation,
    );
  }

  /// Volume le plus fort entre [start] et [end].
  double _peak(
    List<double> loudness,
    Duration window,
    Duration start,
    Duration end,
  ) {
    if (loudness.isEmpty || window <= Duration.zero) return 0;
    final from = (start.inMilliseconds / window.inMilliseconds)
        .floor()
        .clamp(0, loudness.length);
    final to = (end.inMilliseconds / window.inMilliseconds)
        .ceil()
        .clamp(0, loudness.length);
    var peak = 0.0;
    for (var k = from; k < to; k++) {
      if (loudness[k] > peak) peak = loudness[k];
    }
    return peak;
  }

  int _countReactions(String text) {
    final lower = text.toLowerCase();
    var count = '!'.allMatches(text).length;
    count += '?'.allMatches(text).length ~/ 2; // une question compte moitié
    count += _laughter.allMatches(lower).length * 2;
    for (final pattern in _reactionPatterns) {
      count += pattern.allMatches(lower).length;
    }
    return count;
  }

  static bool _endsSentence(String text) =>
      RegExp(r'[.!?…]["»”)\]]?\s*$').hasMatch(text.trim());

  static String _title(String text) {
    final clean = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return clean.length <= 60 ? clean : '${clean.substring(0, 57)}…';
  }

  static String _clock(Duration d) =>
      '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}


/// Garde les 3 plus grandes valeurs vues, pour en faire la moyenne.
class _Top3 {
  double a = 0, b = 0, c = 0;
  int count = 0;

  void add(double v) {
    count++;
    if (v > a) {
      c = b;
      b = a;
      a = v;
    } else if (v > b) {
      c = b;
      b = v;
    } else if (v > c) {
      c = v;
    }
  }

  double get average {
    if (count == 0) return 0;
    final k = math.min(count, 3);
    return (a + (k > 1 ? b : 0) + (k > 2 ? c : 0)) / k;
  }
}
