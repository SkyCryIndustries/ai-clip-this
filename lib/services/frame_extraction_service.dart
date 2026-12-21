
class FrameExtractionService {
  List<Duration> generateFrameTimestamps({
    required Duration videoDuration,
    int intervalSeconds = 1,
  }) {
    if (videoDuration.inSeconds <= 0 ||
        intervalSeconds <= 0) {
      return [];
    }

    final timestamps = <Duration>[];

    for (int seconds = 0;
        seconds < videoDuration.inSeconds;
        seconds += intervalSeconds) {
      timestamps.add(Duration(seconds: seconds));
    }

    return timestamps;
  }
}
