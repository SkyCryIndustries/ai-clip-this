import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/services/sound/audio_events.dart';

void main() {
  const window = Duration(milliseconds: 500);
  // 4 fenêtres : voix off forte, voix off forte, rires faibles, silence.
  const events = AudioEvents(
    window: window,
    laughter: [0, 0, 0.9, 0],
    applause: [0, 0, 0, 0],
    scream: [0, 0, 0, 0],
    impact: [0, 0, 0, 0],
    speech: [0.95, 0.95, 0.2, 0],
  );
  const loudness = [1.0, 1.0, 0.3, 0.0];

  test('les rires passent devant une voix off forte', () {
    final sound = events.highlightSound(loudness, window);
    expect(sound[2], greaterThan(0.8));
    expect(sound[0], lessThan(0.05));
  });

  test('explication : « Rires »', () {
    expect(events.dominantLabel(Duration.zero, const Duration(seconds: 2)),
        'Rires');
    expect(events.dominantLabel(Duration.zero, const Duration(seconds: 1)),
        isNull);
  });
}
