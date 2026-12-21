import 'dart:math' as math;

import '../models/audio_analysis.dart';
import '../models/video_analysis.dart';
import 'clip_scoring_service.dart';
import 'clip_selection_service.dart';

/// Trouve les moments forts d'une vidéo à partir de sa transcription et de
/// son volume sonore. Tout est calculé sur l'appareil, sans IA externe.
///
/// 1. On génère des extraits candidats qui commencent et finissent sur une
///    phrase (pas de coupe au milieu d'un mot), de 1 à 3 minutes : TikTok
///    ne rémunère que les vidéos d'au moins 1 minute.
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

  static const minLength = Duration(seconds: 60);
  static const maxLength = Duration(minutes: 3);
  static const idealLength = Duration(seconds: 75);

  /// Longueurs visées pour les extraits candidats.
  static const _targets = [
    Duration(seconds: 60),
    Duration(seconds: 75),
    Duration(seconds: 90),
    Duration(seconds: 120),
    Duration(seconds: 180),
  ];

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
    int maxClips = 5,
  }) {
    final candidates = transcript.isEmpty
        ? _candidatesFromAudioOnly(loudness, loudnessWindow, videoDuration)
        : _candidatesFromTranscript(transcript, loudness, loudnessWindow);

    return _selection.selectTopClips(candidates, limit: maxClips);
  }

  // --- Génération des candidats -------------------------------------------

  List<ClipCandidate> _candidatesFromTranscript(
    List<TranscriptSegment> segments,
    List<double> loudness,
    Duration window,
  ) {
    final result = <ClipCandidate>[];

    for (var i = 0; i < segments.length; i++) {
      var targetIndex = 0;
      for (var j = i;
          j < segments.length && targetIndex < _targets.length;
          j++) {
        final length = segments[j].end - segments[i].start;
        if (length > maxLength) break;
        if (length >= _targets[targetIndex] && length >= minLength) {
          result.add(_score(segments, i, j, loudness, window));
          // Passe à la longueur visée suivante.
          while (targetIndex < _targets.length &&
              length >= _targets[targetIndex]) {
            targetIndex++;
          }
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
  ) {
    final result = <ClipCandidate>[];
    if (videoDuration < minLength) return result;

    const step = Duration(seconds: 5);
    for (var start = Duration.zero;
        start + idealLength <= videoDuration;
        start += step) {
      final end = start + idealLength;
      final audio = _audioInterest(loudness, window, start, end);
      result.add(_scoring.createCandidate(
        start: start,
        end: end,
        title: 'Moment fort à ${_clock(start)}',
        visualInterest: 0.5,
        audioInterest: audio,
        dialogueInterest: 0,
        contextRelevance: 0.5,
        pacing: 0.5,
      ));
    }
    return result;
  }

  // --- Notation ------------------------------------------------------------

  ClipCandidate _score(
    List<TranscriptSegment> segments,
    int first,
    int last,
    List<double> loudness,
    Duration window,
  ) {
    final start = segments[first].start;
    final end = segments[last].end;
    final seconds = math.max(1, (end - start).inMilliseconds / 1000);
    final parts = segments.sublist(first, last + 1);
    final text = parts.map((s) => s.text).join(' ');

    // Réactions dans le texte, ramenées à 10 secondes.
    final reactions = _countReactions(text);
    final dialogue = (reactions * 10 / seconds / 2).clamp(0.0, 1.0);

    // Débit : ~1 mot/s = mou, ~3,5 mots/s = très dynamique.
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final pacing = ((words.length / seconds - 1) / 2.5).clamp(0.0, 1.0);

    // Passage complet : commence après une fin de phrase, finit sur une.
    final startsClean = first == 0 || _endsSentence(segments[first - 1].text);
    final endsClean = _endsSentence(segments[last].text);
    final hook = RegExp(r'[!?]').hasMatch(segments[first].text);
    final context =
        (startsClean ? 0.4 : 0.0) + (endsClean ? 0.4 : 0.0) + (hook ? 0.2 : 0.0);

    final candidate = _scoring.createCandidate(
      start: start,
      end: end,
      title: _title(segments[first].text),
      // Pas encore d'analyse de l'image : valeur neutre.
      visualInterest: 0.5,
      audioInterest: _audioInterest(loudness, window, start, end),
      dialogueInterest: dialogue,
      contextRelevance: context,
      pacing: pacing,
    );

    // Légère préférence pour les extraits proches de 1 min 15.
    final gap = (seconds - idealLength.inSeconds).abs() / idealLength.inSeconds;
    final lengthFactor = 1 - 0.15 * gap.clamp(0.0, 1.0);

    return ClipCandidate(
      start: candidate.start,
      end: candidate.end,
      score: candidate.score * lengthFactor,
      title: candidate.title,
      explanation: candidate.explanation,
    );
  }

  /// Moyenne des 3 fenêtres les plus fortes de l'extrait.
  double _audioInterest(
    List<double> loudness,
    Duration window,
    Duration start,
    Duration end,
  ) {
    if (loudness.isEmpty || window <= Duration.zero) return 0;
    final from = (start.inMilliseconds / window.inMilliseconds).floor();
    final to = (end.inMilliseconds / window.inMilliseconds).ceil();
    final slice = loudness.sublist(
      from.clamp(0, loudness.length),
      to.clamp(0, loudness.length),
    );
    if (slice.isEmpty) return 0;
    final top = ([...slice]..sort((a, b) => b.compareTo(a))).take(3).toList();
    return top.reduce((a, b) => a + b) / top.length;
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
