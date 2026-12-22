import 'media_pass.dart';

Future<MediaPassResult?> runMediaPass({
  required String path,
  required Duration videoDuration,
  void Function(Duration done)? onProgress,
}) async =>
    null;

Future<void> cleanupMediaPass() async {}
