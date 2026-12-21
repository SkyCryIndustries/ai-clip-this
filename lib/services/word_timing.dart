import '../models/audio_analysis.dart';

/// Un morceau de texte décodé par Whisper, avec ses temps.
class TimedToken {
  const TimedToken(this.text, this.start, this.end);

  final String text;
  final Duration start;
  final Duration end;
}

/// Découpe une phrase en mots horodatés.
///
/// Whisper donne le temps de chaque « token » (morceau de mot). On regroupe
/// les tokens en mots. Le texte des mots vient toujours de la phrase
/// elle-même : un token peut couper un caractère accentué en deux, la
/// phrase complète, elle, est toujours correcte.
///
/// Si les tokens ne correspondent pas aux mots de la phrase, on répartit le
/// temps de la phrase selon la longueur de chaque mot.
List<TranscriptWord> timeWords({
  required String text,
  required Duration start,
  required Duration end,
  List<TimedToken> tokens = const [],
}) {
  final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final wordList = words.toList();
  if (wordList.isEmpty) return const [];

  final fromTokens = _groupTokens(tokens);
  if (fromTokens.length == wordList.length) {
    final result = <TranscriptWord>[];
    var previousEnd = start;
    for (var i = 0; i < wordList.length; i++) {
      var s = _clamp(fromTokens[i].start, start, end);
      var e = _clamp(fromTokens[i].end, start, end);
      if (s < previousEnd) s = previousEnd;
      if (e < s) e = s;
      result.add(TranscriptWord(start: s, end: e, text: wordList[i]));
      previousEnd = e;
    }
    return result;
  }

  return _proportional(wordList, start, end);
}

List<TimedToken> _groupTokens(List<TimedToken> tokens) {
  final groups = <TimedToken>[];
  for (final t in tokens) {
    final raw = t.text;
    // Jetons spéciaux de Whisper : [_BEG_], [_TT_42], <|fr|>…
    if (raw.isEmpty || raw.startsWith('[_') || raw.startsWith('<|')) continue;
    final startsWord = raw.startsWith(' ') || groups.isEmpty;
    final piece = raw.trim();
    if (piece.isEmpty) continue;
    if (startsWord) {
      groups.add(TimedToken(piece, t.start, t.end));
    } else {
      final last = groups.removeLast();
      groups.add(TimedToken(last.text + piece, last.start, t.end));
    }
  }
  return groups;
}

List<TranscriptWord> _proportional(
  List<String> words,
  Duration start,
  Duration end,
) {
  final total = words.fold<int>(0, (n, w) => n + w.length + 1);
  final span = (end - start).inMicroseconds;
  final result = <TranscriptWord>[];
  var cursor = 0;
  for (final w in words) {
    final s = start + Duration(microseconds: span * cursor ~/ total);
    cursor += w.length + 1;
    final e = start + Duration(microseconds: span * cursor ~/ total);
    result.add(TranscriptWord(start: s, end: e, text: w));
  }
  return result;
}

Duration _clamp(Duration d, Duration min, Duration max) =>
    d < min ? min : (d > max ? max : d);
