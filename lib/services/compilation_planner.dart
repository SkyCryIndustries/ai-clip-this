import 'dart:math' as math;

import '../models/audio_analysis.dart';
import '../models/clip_length.dart';
import '../models/compilation.dart';
import 'sound/audio_events.dart';
import 'video_signals.dart';

/// Compose une compilation : découpe la vidéo à chaque changement de plan,
/// note chaque petit extrait, et garde les meilleurs jusqu'à la durée
/// choisie.
///
/// Ordre de lecture : le meilleur extrait en premier (pour accrocher dès
/// la première seconde), puis les autres dans l'ordre de la vidéo.
class CompilationPlanner {
  const CompilationPlanner();

  // Sons reconnus de l'appel en cours (pour l'explication des extraits).
  static AudioEvents? _events;

  /// Un plan plus court est ignoré (trop bref pour être compris).
  static const minPart = Duration(milliseconds: 1500);

  CompilationPlan plan({
    required VideoSignals signals,
    required List<double> loudness,
    required Duration loudnessWindow,
    required Duration videoDuration,
    List<TranscriptSegment> transcript = const [],
    ClipLength length = ClipLength.short,
    AudioEvents? events,
  }) {
    _events = events;
    // Un plan plus long que [maxPart] est découpé : on n'en garde que les
    // meilleurs passages de [window].
    final window = length.excerpt;
    final maxPart = window * 2;
    if (videoDuration <= minPart) return CompilationPlan([]);

    final seconds = videoDuration.inSeconds + 1;
    final sound = [
      for (var b = 0; b < seconds; b++)
        _peak(loudness, loudnessWindow, Duration(seconds: b),
            Duration(seconds: b + 1)),
    ];
    final move = [
      for (var b = 0; b < seconds; b++)
        _peak(signals.motion, const Duration(seconds: 1), Duration(seconds: b),
            Duration(seconds: b + 1)),
    ];
    final words = [for (final s in transcript) ...s.words];

    // 1. Les plans.
    final margin = signals.preciseCuts
        ? const Duration(milliseconds: 40)
        // Coupures approximatives : on rogne un peu plus pour ne jamais
        // montrer le début du plan suivant.
        : const Duration(milliseconds: 500);
    final bounds = <Duration>[
      Duration.zero,
      for (final c in signals.cuts)
        if (c > Duration.zero && c < videoDuration) c,
      videoDuration,
    ];

    // 2. Les extraits candidats.
    final candidates = <ReelPart>[];
    for (var i = 0; i + 1 < bounds.length; i++) {
      final start = i == 0 ? bounds[i] : bounds[i] + margin;
      final end = i + 2 == bounds.length ? bounds[i + 1] : bounds[i + 1] - margin;
      final shot = end - start;
      if (shot < minPart) continue;
      if (shot <= maxPart) {
        candidates.add(_score(start, end, sound, move, words));
      } else {
        candidates.addAll(_bestWindows(start, end, window, sound, move, words));
      }
    }

    // 3. Sélection jusqu'à la durée visée.
    candidates.sort((a, b) => b.score.compareTo(a.score));
    final chosen = <ReelPart>[];
    var total = Duration.zero;
    for (final c in candidates) {
      if (total >= length.ideal) break;
      if (total + c.length > length.max) continue;
      chosen.add(c);
      total += c.length;
    }
    if (chosen.isEmpty) return CompilationPlan([]);

    // 4. Ordre : le meilleur d'abord, puis la chronologie.
    final best = chosen.first;
    final rest = chosen.sublist(1)..sort((a, b) => a.start.compareTo(b.start));
    // Réserve pour « Remplacer » : les autres extraits, du meilleur au
    // moins bon (déjà triés), sans ceux qui chevauchent la sélection.
    final alternates = [
      for (final c in candidates)
        if (!chosen.contains(c) &&
            !chosen.any((k) => c.start < k.end && c.end > k.start))
          c,
    ];
    return CompilationPlan([best, ...rest],
        alternates: alternates.take(300).toList());
  }

  /// Plan trop long : les meilleurs passages de [window], sans chevauchement.
  List<ReelPart> _bestWindows(
    Duration start,
    Duration end,
    Duration window,
    List<double> sound,
    List<double> move,
    List<TranscriptWord> words,
  ) {
    final options = <ReelPart>[];
    const step = Duration(seconds: 2);
    for (var s = start; s + window <= end; s += step) {
      final from = _snapToGap(s, words, start, end);
      final to = _snapToGap(s + window, words, start, end);
      if (to - from < minPart) continue;
      options.add(_score(from, to, sound, move, words));
    }
    options.sort((a, b) => b.score.compareTo(a.score));
    final keep = (end - start).inSeconds ~/ (window.inSeconds * 2) + 1;
    final result = <ReelPart>[];
    for (final o in options) {
      if (result.length >= keep) break;
      if (result.any((r) => o.start < r.end && o.end > r.start)) continue;
      result.add(o);
    }
    return result;
  }

  /// Avec une transcription, on déplace la coupure dans le blanc entre deux
  /// mots le plus proche (jusqu'à 1,5 s), pour ne jamais couper un mot.
  static Duration _snapToGap(
    Duration t,
    List<TranscriptWord> words,
    Duration min,
    Duration max,
  ) {
    if (words.isEmpty) return t;
    const reach = Duration(milliseconds: 1500);
    var inside = false;
    for (final w in words) {
      if (w.start < t && w.end > t) {
        inside = true;
        break;
      }
    }
    if (!inside) return t;
    Duration? best;
    for (var i = 0; i + 1 < words.length; i++) {
      final gap = words[i].end + (words[i + 1].start - words[i].end) ~/ 2;
      if ((gap - t).abs() <= reach &&
          gap >= min &&
          gap <= max &&
          (best == null || (gap - t).abs() < (best - t).abs())) {
        best = gap;
      }
    }
    return best ?? t;
  }

  ReelPart _score(
    Duration start,
    Duration end,
    List<double> sound,
    List<double> move,
    List<TranscriptWord> words,
  ) {
    final from = start.inSeconds.clamp(0, sound.length - 1);
    final to = (end.inMilliseconds / 1000).ceil().clamp(from + 1, sound.length);
    final s = sound.sublist(from, to);
    final m = move.sublist(from, to);

    double top2(List<double> v) {
      final sorted = [...v]..sort((a, b) => b.compareTo(a));
      final k = math.min(2, sorted.length);
      return k == 0 ? 0 : sorted.take(k).reduce((a, b) => a + b) / k;
    }

    // Choc : mouvement brusque suivi d'un bruit fort dans les 2 secondes.
    var impact = 0.0;
    for (var k = 0; k < m.length; k++) {
      final soon = s
          .sublist(k, math.min(k + 3, s.length))
          .fold<double>(0, (a, b) => math.max(a, b));
      impact = math.max(impact, math.min(m[k], soon));
    }

    final audio = top2(s), visual = top2(m);
    final length = (end - start).inMilliseconds / 1000;

    double raw;
    final reasons = <String>[];
    if (words.isNotEmpty) {
      final spoken = [
        for (final w in words)
          if (w.start >= start && w.end <= end) w.text,
      ].join(' ');
      final reactions = RegExp(r'[!?]').allMatches(spoken).length +
          RegExp(r'\b(ha){2,}\b|\bwow\b|incroyable|regarde|dingue|oh non',
                  caseSensitive: false)
              .allMatches(spoken)
              .length;
      final dialogue = (reactions * 10 / math.max(length, 1) / 2).clamp(0.0, 1.0);
      raw = 0.3 * audio + 0.3 * visual + 0.15 * impact + 0.25 * dialogue;
      if (dialogue >= 0.5) reasons.add('Réactions');
    } else {
      raw = 0.4 * audio + 0.4 * visual + 0.2 * impact;
    }
    final heard = _events?.dominantLabel(start, end);
    if (heard != null) reasons.insert(0, heard);
    if (impact >= 0.6) reasons.insert(heard == null ? 0 : 1, 'Chute ou choc');
    if (visual >= 0.7) reasons.add('Action');
    if (heard == null && audio >= 0.7) reasons.add('Pic sonore');

    // Un extrait de moins de 3 s est moins satisfaisant à regarder.
    if (length < 3) raw *= 0.8;

    return ReelPart(
      start: start,
      end: end,
      score: (raw * 100).clamp(0.0, 100.0),
      reason: reasons.isEmpty ? 'Extrait' : reasons.join(' • '),
    );
  }

  static double _peak(
    List<double> values,
    Duration window,
    Duration start,
    Duration end,
  ) {
    if (values.isEmpty || window <= Duration.zero) return 0;
    final from = (start.inMilliseconds / window.inMilliseconds)
        .floor()
        .clamp(0, values.length);
    final to = (end.inMilliseconds / window.inMilliseconds)
        .ceil()
        .clamp(0, values.length);
    var peak = 0.0;
    for (var k = from; k < to; k++) {
      if (values[k] > peak) peak = values[k];
    }
    return peak;
  }
}
