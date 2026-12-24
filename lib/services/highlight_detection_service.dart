import 'dart:math' as math;

import '../models/audio_analysis.dart';
import '../models/clip_length.dart';
import '../models/video_analysis.dart';
import 'clip_scoring_service.dart';
import 'clip_selection_service.dart';
import 'sound/audio_events.dart';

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

  /// Sons reconnus (explication des clips en analyse rapide).
  AudioEvents? _events;

  /// Mouvement à l'écran (une valeur par seconde), s'il a été mesuré.
  List<double> _motion = const [];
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
    List<double> motion = const [],
    ClipLength length = ClipLength.short,
    int maxClips = 5,
  }) {
    if (transcript.isNotEmpty) _motion = motion;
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
    final moves = List<double>.filled(n, 0);
    final endsSentence = List<bool>.filled(n, false);
    final hooks = List<bool>.filled(n, false);
    final wordPattern = RegExp(r'\S+');

    for (var k = 0; k < n; k++) {
      final text = segments[k].text;
      reactions[k + 1] = reactions[k] + _countReactions(text);
      words[k + 1] = words[k] + wordPattern.allMatches(text).length;
      peaks[k] = _peak(loudness, window, segments[k].start, segments[k].end);
      moves[k] = _peak(_motion, const Duration(seconds: 1), segments[k].start,
          segments[k].end);
      endsSentence[k] = _endsSentence(text);
      hooks[k] = text.contains('!') || text.contains('?');
    }

    final result = <ClipCandidate>[];
    final targets = clipLength.targets;

    for (var i = 0; i < n; i++) {
      final top = _Top(clipLength.peaks);
      final topMove = _Top(clipLength.peaks);
      var targetIndex = 0;
      for (var j = i; j < n && targetIndex < targets.length; j++) {
        top.add(peaks[j]);
        topMove.add(moves[j]);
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
          // Mouvement à l'écran s'il a été mesuré, sinon valeur neutre.
          visualInterest: _motion.isEmpty ? 0.5 : topMove.average,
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

  /// Vidéo sans parole (musique, sport…) : volume seul.
  List<ClipCandidate> _candidatesFromAudioOnly(
    List<double> loudness,
    Duration window,
    Duration videoDuration,
    ClipLength clipLength,
  ) =>
      _quickCandidates(
        loudness: loudness,
        loudnessWindow: window,
        motion: const [],
        motionWindow: const Duration(seconds: 1),
        videoDuration: videoDuration,
        clipLength: clipLength,
      );

  /// Analyse rapide : images et sons, sans la parole.
  ///
  /// [motion] : mouvement normalisé, une valeur par [motionWindow].
  List<ClipCandidate> detectQuick({
    required List<double> loudness,
    required Duration loudnessWindow,
    required List<double> motion,
    required Duration motionWindow,
    required Duration videoDuration,
    ClipLength length = ClipLength.short,
    int maxClips = 5,
    AudioEvents? events,
  }) {
    _events = events;
    final candidates = _quickCandidates(
      loudness: loudness,
      loudnessWindow: loudnessWindow,
      motion: motion,
      motionWindow: motionWindow,
      videoDuration: videoDuration,
      clipLength: length,
    );
    return _selection.selectTopClips(candidates, limit: maxClips);
  }

  List<ClipCandidate> _quickCandidates({
    required List<double> loudness,
    required Duration loudnessWindow,
    required List<double> motion,
    required Duration motionWindow,
    required Duration videoDuration,
    required ClipLength clipLength,
  }) {
    final result = <ClipCandidate>[];
    if (videoDuration < clipLength.min) return result;

    // Si la vidéo est plus courte que la longueur idéale, un seul clip.
    final size =
        videoDuration < clipLength.ideal ? videoDuration : clipLength.ideal;

    // Mesures par seconde, calculées une fois.
    const block = Duration(seconds: 1);
    final blockCount = videoDuration.inSeconds;
    final hasMotion = motion.isNotEmpty;
    final sound = [
      for (var b = 0; b < blockCount; b++)
        _peak(loudness, loudnessWindow, block * b, block * (b + 1)),
    ];
    final move = [
      for (var b = 0; b < blockCount; b++)
        hasMotion ? _peak(motion, motionWindow, block * b, block * (b + 1)) : 0.0,
    ];
    // « Impact » : un mouvement brusque accompagné d'un son fort dans les
    // 2 secondes (chute + choc, gag + rires).
    final impact = [
      for (var b = 0; b < blockCount; b++)
        math.min(
          move[b],
          [for (var k = b; k <= b + 2 && k < blockCount; k++) sound[k]]
              .reduce(math.max),
        ),
    ];

    final blocksPerClip = size.inSeconds;
    const step = 5; // une position de départ toutes les 5 s

    for (var start = 0; start + blocksPerClip <= blockCount; start += step) {
      final soundTop = _Top(clipLength.peaks);
      final moveTop = _Top(clipLength.peaks);
      // Le plus gros choc (clips courts) ou les plus gros (clips longs).
      final impactTop = _Top(clipLength.peaks ~/ 3);
      var activity = 0.0;
      var peakBlock = start;
      var peakValue = -1.0;
      for (var k = start; k < start + blocksPerClip; k++) {
        soundTop.add(sound[k]);
        moveTop.add(move[k]);
        impactTop.add(impact[k]);
        activity += move[k];
        final excitement = sound[k] + move[k];
        if (excitement > peakValue) {
          peakValue = excitement;
          peakBlock = k;
        }
      }
      activity /= blocksPerClip;
      final bestImpact = impactTop.average;

      final audio = soundTop.average;
      final visual = moveTop.average;
      final double raw = hasMotion
          ? 0.35 * visual + 0.35 * audio + 0.2 * bestImpact + 0.1 * activity
          : audio;

      final heard = _events?.dominantLabel(
          block * start, block * (start + blocksPerClip));
      final reasons = <String>[
        ?heard,
        if (bestImpact >= 0.6) 'Chute ou choc probable (image + son)',
        if (visual >= 0.7) 'Mouvement brusque',
        if (heard == null && audio >= 0.7) 'Pic sonore',
        if (activity >= 0.5) 'Beaucoup d’action',
      ];

      final candidate = ClipCandidate(
        start: block * start,
        end: block * (start + blocksPerClip),
        score: raw * 100,
        title: 'Moment fort vers ${_clock(block * peakBlock)}',
        explanation:
            reasons.isEmpty ? 'Passage à examiner davantage.' : reasons.join(' • '),
      );
      result.add(
          _withLengthPreference(candidate, blocksPerClip, clipLength));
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


/// Garde les [size] plus grandes valeurs vues, pour en faire la moyenne.
class _Top {
  _Top(this.size);

  final int size;

  /// Du plus grand au plus petit.
  final List<double> _values = [];

  void add(double v) {
    if (_values.length == size && v <= _values.last) return;
    var i = _values.length;
    while (i > 0 && _values[i - 1] < v) {
      i--;
    }
    _values.insert(i, v);
    if (_values.length > size) _values.removeLast();
  }

  double get average =>
      _values.isEmpty ? 0 : _values.reduce((a, b) => a + b) / _values.length;
}
