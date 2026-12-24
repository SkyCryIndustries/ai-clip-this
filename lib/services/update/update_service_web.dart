import 'update_service.dart';

UpdateService createUpdateService() => _WebUpdateService();

class _WebUpdateService implements UpdateService {
  @override
  bool get supported => false;

  @override
  String get installLabel => '';

  @override
  Future<String?> lastUpdateProblem() async => null;

  @override
  Future<void> cleanup() async {}

  @override
  Future<UpdateCheck> check() async =>
      const UpdateUnavailable('La version web est toujours à jour.');

  @override
  Future<void> install(
    AvailableUpdate update, {
    void Function(double progress, String message)? onProgress,
  }) async {}
}
