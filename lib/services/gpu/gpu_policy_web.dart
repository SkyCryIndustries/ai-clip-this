/// Navigateur : Whisper reste sur le processeur.
class GpuPolicy {
  static Future<bool> shouldUseGpu() async => false;
  static Future<void> beginTrial() async {}
  static Future<void> trialSucceeded() async {}
  static Future<void> setEnabled(bool enabled) async {}
  static Future<GpuStatus> status() async => GpuStatus.unsupported;
}

enum GpuStatus { unsupported, enabled, disabledByUser, disabledAfterCrash }
