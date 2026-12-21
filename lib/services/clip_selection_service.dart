
import '../models/video_analysis.dart';

class ClipSelectionService {
  List<ClipCandidate> selectTopClips(
    List<ClipCandidate> candidates, {
    int limit = 10,
  }) {
    if (limit <= 0 || candidates.isEmpty) {
      return [];
    }

    final sortedCandidates = [...candidates]
      ..sort((a, b) => b.score.compareTo(a.score));

    final selected = <ClipCandidate>[];

    for (final candidate in sortedCandidates) {
      if (selected.length >= limit) break;

      final overlaps = selected.any((existing) {
        return candidate.start < existing.end &&
            candidate.end > existing.start;
      });

      if (!overlaps) {
        selected.add(candidate);
      }
    }

    return selected;
  }
}
