import '../../models/video_project.dart';
import 'project_storage.dart';

ProjectStorage createStorage() => _WebStorage();

/// Navigateur : rien n'est gardé après la fermeture de la page.
class _WebStorage implements ProjectStorage {
  @override
  bool get persistent => false;

  @override
  Future<List<VideoProject>> loadAll() async => [];

  @override
  Future<void> save(VideoProject project) async {}

  @override
  Future<void> delete(VideoProject project) async {}

  @override
  Future<String> keepVideo(String pickedPath, String projectId) async =>
      pickedPath;

  @override
  bool videoExists(VideoProject project) => project.bytes != null;
}
