
import '../models/video_analysis.dart';

class ClipScoringService {
  ClipCandidate createCandidate({
    required Duration start,
    required Duration end,
    required String title,
    required double visualInterest,
    required double audioInterest,
    required double dialogueInterest,
    required double contextRelevance,
    required double pacing,
  }) {
    final visual = _normalize(visualInterest);
    final audio = _normalize(audioInterest);
    final dialogue = _normalize(dialogueInterest);
    final context = _normalize(contextRelevance);
    final rhythm = _normalize(pacing);

    final score = (
      visual * 25 +
      audio * 25 +
      dialogue * 25 +
      context * 15 +
      rhythm * 10
    );

    return ClipCandidate(
      start: start,
      end: end,
      score: score,
      title: title,
      explanation: _buildExplanation(
        visual,
        audio,
        dialogue,
        context,
        rhythm,
      ),
    );
  }

  double _normalize(double value) {
    return value.clamp(0.0, 1.0).toDouble();
  }

  String _buildExplanation(
    double visual,
    double audio,
    double dialogue,
    double context,
    double rhythm,
  ) {
    final reasons = <String>[];

    if (visual >= 0.7) reasons.add('Intérêt visuel élevé');
    if (audio >= 0.7) reasons.add('Événement sonore intéressant');
    if (dialogue >= 0.7) reasons.add('Dialogue prometteur');
    if (context >= 0.7) reasons.add('Contexte cohérent');
    if (rhythm >= 0.7) reasons.add('Bon dynamisme');

    if (reasons.isEmpty) {
      return 'Passage à examiner davantage.';
    }

    return reasons.join(' • ');
  }
}
